/**
 * @description Inbound REST API for partner channels.
 *
 *   POST /services/apexrest/loan-applications/v1
 *   GET  /services/apexrest/loan-applications/v1/{externalReference}
 *
 * - Strict JSON contract (`deserializeStrict`): unknown fields are rejected.
 * - Field-level validation with all errors returned at once (400).
 * - Idempotent POST: `externalReference` is the idempotency key; repeating a
 *   request returns the existing application (200) instead of a duplicate.
 * - Runs in USER_MODE as the integration user (see `Credit_Integration`
 *   permission set); responses go through `Security.stripInaccessible`.
 * - Internal errors are logged with a correlation id that is returned to the
 *   caller; stack traces are never exposed.
 * @group Integration
 */
@RestResource(urlMapping='/loan-applications/v1/*')
global inherited sharing class LoanApplicationRestResource {
  private static final Pattern REFERENCE_PATTERN = Pattern.compile(
    '^[A-Za-z0-9_-]{6,64}$'
  );
  private static final Set<String> METHODS = new Set<String>{ 'PRICE', 'SAC' };

  /** @description Request contract. */
  public class ApplicationRequest {
    public String externalReference;
    public String customerDocument;
    public Decimal requestedAmount;
    public Integer termMonths;
    public String amortizationMethod;
    public String purpose;

    /** @description Validates the payload. @return Errors (empty when valid). */
    public List<String> validate() {
      List<String> errors = new List<String>();
      if (
        externalReference == null ||
        !REFERENCE_PATTERN.matcher(externalReference).matches()
      ) {
        errors.add(
          'externalReference is required: 6-64 chars, letters, digits, "-" or "_".'
        );
      }
      if (String.isBlank(customerDocument)) {
        errors.add('customerDocument is required.');
      }
      if (requestedAmount == null || requestedAmount <= 0) {
        errors.add('requestedAmount must be greater than zero.');
      }
      if (termMonths == null || termMonths <= 0) {
        errors.add('termMonths must be greater than zero.');
      }
      if (
        amortizationMethod != null &&
        !METHODS.contains(amortizationMethod.toUpperCase())
      ) {
        errors.add('amortizationMethod must be PRICE or SAC.');
      }
      return errors;
    }
  }

  /** @description Error response contract. */
  public class ErrorResponse {
    public String code;
    public List<String> messages;
    public String correlationId;

    /** @description Builds an error. @param code Machine code. @param messages Details. */
    public ErrorResponse(String code, List<String> messages) {
      this.code = code;
      this.messages = messages;
      this.correlationId = Logger.correlationId();
    }
  }

  /**
   * @description Creates (or idempotently returns) a submitted application.
   */
  @HttpPost
  global static void createApplication() {
    RestResponse response = RestContext.response;
    try {
      ApplicationRequest body = parse(RestContext.request.requestBody);
      List<String> errors = body.validate();
      if (!errors.isEmpty()) {
        respond(response, 400, new ErrorResponse('VALIDATION_ERROR', errors));
        return;
      }
      List<Loan_Application__c> existing = new LoanApplicationSelector()
        .selectByExternalReferences(new Set<String>{ body.externalReference });
      if (!existing.isEmpty()) {
        respond(response, 200, toResource(existing[0]));
        return;
      }
      String document = body.customerDocument.replaceAll('[^0-9]', '');
      Customer__c customer = new CustomerSelector()
        .selectByDocumentNumbers(new Set<String>{ document })
        .get(document);
      if (customer == null) {
        respond(
          response,
          422,
          new ErrorResponse(
            'CUSTOMER_NOT_FOUND',
            new List<String>{ 'Unknown customerDocument.' }
          )
        );
        return;
      }
      LoanApplicationService.ApplicationInput input = new LoanApplicationService.ApplicationInput();
      input.customerId = customer.Id;
      input.requestedAmount = body.requestedAmount;
      input.termMonths = body.termMonths;
      input.amortizationMethod = body.amortizationMethod == null
        ? null
        : body.amortizationMethod.toUpperCase();
      input.purpose = body.purpose;
      input.channel = 'API';
      input.externalReference = body.externalReference;
      input.submit = true;
      Loan_Application__c created = new LoanApplicationService()
        .createApplication(input);
      respond(
        response,
        201,
        toResource(
          new LoanApplicationSelector()
            .selectByIds(new Set<Id>{ created.Id })[0]
        )
      );
    } catch (JSONException malformed) {
      respond(
        response,
        400,
        new ErrorResponse(
          'MALFORMED_JSON',
          new List<String>{ malformed.getMessage() }
        )
      );
    } catch (MalformedRequestException emptyBody) {
      respond(
        response,
        400,
        new ErrorResponse(
          'MALFORMED_JSON',
          new List<String>{ emptyBody.getMessage() }
        )
      );
    } catch (LoanApplicationService.ServiceException policyError) {
      respond(
        response,
        422,
        new ErrorResponse(
          'POLICY_VIOLATION',
          new List<String>{ policyError.getMessage() }
        )
      );
    } catch (Exception unexpected) {
      Logger.error(
        'LoanApplicationRestResource.createApplication',
        'Unexpected error',
        unexpected
      );
      respond(
        response,
        500,
        new ErrorResponse(
          'INTERNAL_ERROR',
          new List<String>{
            'Unexpected error. Quote the correlationId to support.'
          }
        )
      );
    } finally {
      Logger.flush();
    }
  }

  /**
   * @description Returns an application by external reference.
   */
  @HttpGet
  global static void getApplication() {
    RestResponse response = RestContext.response;
    String uri = RestContext.request.requestURI;
    String reference = uri.substring(uri.lastIndexOf('/') + 1);
    if (!REFERENCE_PATTERN.matcher(reference).matches()) {
      respond(
        response,
        400,
        new ErrorResponse(
          'VALIDATION_ERROR',
          new List<String>{ 'Invalid externalReference.' }
        )
      );
      return;
    }
    List<Loan_Application__c> found = new LoanApplicationSelector()
      .selectByExternalReferences(new Set<String>{ reference });
    if (found.isEmpty()) {
      respond(
        response,
        404,
        new ErrorResponse(
          'NOT_FOUND',
          new List<String>{ 'Application not found.' }
        )
      );
      return;
    }
    respond(response, 200, toResource(found[0]));
  }

  private static ApplicationRequest parse(Blob body) {
    if (body == null || String.isBlank(body.toString())) {
      throw new MalformedRequestException('Request body is required.');
    }
    return (ApplicationRequest) JSON.deserializeStrict(
      body.toString(),
      ApplicationRequest.class
    );
  }

  private static Map<String, Object> toResource(Loan_Application__c record) {
    Loan_Application__c visible = (Loan_Application__c) Security.stripInaccessible(
        AccessType.READABLE,
        new List<Loan_Application__c>{ record }
      )
      .getRecords()[0];
    return new Map<String, Object>{
      'id' => visible.Id,
      'applicationNumber' => visible.Name,
      'externalReference' => visible.External_Reference__c,
      'status' => visible.Status__c,
      'requestedAmount' => visible.Requested_Amount__c,
      'termMonths' => visible.Term_Months__c,
      'amortizationMethod' => visible.Amortization_Method__c,
      'preApprovalDecision' => visible.Pre_Approval_Decision__c
    };
  }

  private static void respond(
    RestResponse response,
    Integer statusCode,
    Object body
  ) {
    response.statusCode = statusCode;
    response.addHeader('Content-Type', 'application/json');
    response.responseBody = Blob.valueOf(JSON.serialize(body, true));
  }

  /** @description Empty or unreadable request body. */
  public class MalformedRequestException extends Exception {
  }
}
