/**
 * @description Inbound REST contract: happy path, validation, idempotency,
 * unknown customer, malformed payloads and GET.
 */
@IsTest
private class LoanApplicationRestResourceTest {
  private static final String DOCUMENT = '98765432100';

  @TestSetup
  static void setup() {
    Customer__c customer = TestDataFactory.buildCustomer();
    customer.Document_Number__c = DOCUMENT;
    insert customer;
  }

  private static RestResponse post(String body) {
    RestRequest request = new RestRequest();
    request.requestURI = '/services/apexrest/loan-applications/v1';
    request.httpMethod = 'POST';
    request.requestBody = body == null ? null : Blob.valueOf(body);
    RestContext.request = request;
    RestContext.response = new RestResponse();
    LoanApplicationRestResource.createApplication();
    return RestContext.response;
  }

  private static RestResponse get(String reference) {
    RestRequest request = new RestRequest();
    request.requestURI = '/services/apexrest/loan-applications/v1/' + reference;
    request.httpMethod = 'GET';
    RestContext.request = request;
    RestContext.response = new RestResponse();
    LoanApplicationRestResource.getApplication();
    return RestContext.response;
  }

  private static String validBody(String reference) {
    return JSON.serialize(
      new Map<String, Object>{
        'externalReference' => reference,
        'customerDocument' => '987.654.321-00',
        'requestedAmount' => 15000,
        'termMonths' => 12,
        'amortizationMethod' => 'sac',
        'purpose' => 'Vehicle'
      }
    );
  }

  private static Map<String, Object> json(RestResponse response) {
    return (Map<String, Object>) JSON.deserializeUntyped(
      response.responseBody.toString()
    );
  }

  @IsTest
  static void createsSubmittedApplication() {
    Test.setMock(HttpCalloutMock.class, CreditBureauCalloutMock.success(800));
    Test.startTest();
    RestResponse response = post(validBody('PARTNER-0001'));
    Test.stopTest();
    Assert.areEqual(201, response.statusCode, response.responseBody.toString());
    Map<String, Object> body = json(response);
    Assert.areEqual(
      'Submitted',
      body.get('status'),
      'API applications are submitted'
    );
    Assert.areEqual('SAC', body.get('amortizationMethod'), 'Method normalized');
    Loan_Application__c saved = [
      SELECT Channel__c, Customer__r.Document_Number__c
      FROM Loan_Application__c
    ];
    Assert.areEqual('API', saved.Channel__c, 'Channel stamped');
    Assert.areEqual(
      DOCUMENT,
      saved.Customer__r.Document_Number__c,
      'Customer matched by normalized document'
    );
  }

  @IsTest
  static void repeatedRequestIsIdempotent() {
    Test.setMock(HttpCalloutMock.class, CreditBureauCalloutMock.success(800));
    Test.startTest();
    post(validBody('PARTNER-0002'));
    RestResponse second = post(validBody('PARTNER-0002'));
    Test.stopTest();
    Assert.areEqual(200, second.statusCode, 'Existing returned');
    Assert.areEqual(
      1,
      [SELECT COUNT() FROM Loan_Application__c],
      'No duplicate'
    );
  }

  @IsTest
  static void returnsAllValidationErrors() {
    RestResponse response = post(
      '{"externalReference":"x","requestedAmount":-1,"amortizationMethod":"GERMAN"}'
    );
    Assert.areEqual(400, response.statusCode, 'Bad request');
    Map<String, Object> body = json(response);
    Assert.areEqual('VALIDATION_ERROR', body.get('code'), 'Code');
    Assert.areEqual(
      5,
      ((List<Object>) body.get('messages')).size(),
      'All errors returned at once'
    );
    Assert.isNotNull(body.get('correlationId'), 'Correlation id for support');
  }

  @IsTest
  static void rejectsUnknownFieldsAndMalformedJson() {
    Assert.areEqual(
      400,
      post('{"externalReference":"PARTNER-9","hack":true}').statusCode,
      'Strict contract'
    );
    Assert.areEqual(400, post('{not json').statusCode, 'Malformed');
    Assert.areEqual(400, post(null).statusCode, 'Empty body');
  }

  @IsTest
  static void unknownCustomerIs422() {
    String body = validBody('PARTNER-0003')
      .replace('987.654.321-00', '11111111111');
    RestResponse response = post(body);
    Assert.areEqual(422, response.statusCode, 'Unprocessable');
    Assert.areEqual('CUSTOMER_NOT_FOUND', json(response).get('code'), 'Code');
  }

  @IsTest
  static void outOfPolicyAmountIs422() {
    String body = validBody('PARTNER-0004').replace('15000', '999999');
    RestResponse response = post(body);
    Assert.areEqual(422, response.statusCode, 'Policy violation');
    Assert.areEqual('POLICY_VIOLATION', json(response).get('code'), 'Code');
  }

  @IsTest
  static void getByReference() {
    Test.setMock(HttpCalloutMock.class, CreditBureauCalloutMock.success(800));
    post(validBody('PARTNER-0005'));
    Assert.areEqual(200, get('PARTNER-0005').statusCode, 'Found');
    Assert.areEqual(404, get('PARTNER-0404').statusCode, 'Not found');
    Assert.areEqual(400, get('bad ref!').statusCode, 'Invalid reference');
  }
}
