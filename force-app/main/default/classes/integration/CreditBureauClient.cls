/**
 * @description HTTP client for the (fictional) credit bureau.
 *
 * - Endpoint and credentials come from the `Credit_Bureau` Named Credential /
 *   External Credential: no URLs or secrets in code.
 * - PII is sent in the body (POST), never in the URL, and masked in logs.
 * - Explicit timeout; transient failures (timeouts, 408/429/5xx) are retried
 *   immediately up to `MAX_ATTEMPTS` inside the transaction. If they persist
 *   the exception is flagged `retryable` so the caller (a Queueable) can
 *   reschedule with exponential backoff - Apex cannot sleep, so real backoff
 *   happens across async jobs, not inside one.
 * @group Integration
 */
public inherited sharing class CreditBureauClient {
  @TestVisible
  private static final String ENDPOINT = 'callout:Credit_Bureau/v1/score-requests';
  @TestVisible
  private static final Integer TIMEOUT_MS = 10000;
  @TestVisible
  private static final Integer MAX_ATTEMPTS = 2;
  private static final Set<Integer> RETRYABLE_STATUS = new Set<Integer>{
    408,
    429,
    500,
    502,
    503,
    504
  };
  private static final String SOURCE = 'CreditBureauClient.fetchScore';

  /** @description Bureau response contract. */
  public class BureauScore {
    public Integer score;
    public String riskTier;
    public String reference;
    public Decimal reportedMonthlyDebt;
  }

  /**
   * @description Requests a score for a document number.
   * @param documentNumber Digits-only document.
   * @param correlationId  Propagated as `X-Correlation-Id` for tracing.
   * @return Parsed and validated score.
   * @throws CreditBureauClient.CreditBureauException on failure.
   */
  public BureauScore fetchScore(String documentNumber, String correlationId) {
    if (String.isBlank(documentNumber)) {
      throw newException('Document number is required.', null, false);
    }
    HttpRequest request = new HttpRequest();
    request.setEndpoint(ENDPOINT);
    request.setMethod('POST');
    request.setTimeout(TIMEOUT_MS);
    request.setHeader('Content-Type', 'application/json');
    request.setHeader('Accept', 'application/json');
    request.setHeader(
      'X-Correlation-Id',
      correlationId == null ? '' : correlationId
    );
    request.setBody(
      JSON.serialize(
        new Map<String, Object>{ 'documentNumber' => documentNumber }
      )
    );

    HttpResponse response = sendWithRetry(request, Logger.mask(documentNumber));
    return parse(response);
  }

  private HttpResponse sendWithRetry(
    HttpRequest request,
    String maskedDocument
  ) {
    CreditBureauException lastError;
    for (Integer attempt = 1; attempt <= MAX_ATTEMPTS; attempt++) {
      try {
        HttpResponse response = new Http().send(request);
        Integer status = response.getStatusCode();
        if (status >= 200 && status < 300) {
          Logger.http(
            SOURCE,
            'Score received for ' + maskedDocument,
            status,
            'attempt=' + attempt
          );
          return response;
        }
        Boolean retryable = RETRYABLE_STATUS.contains(status);
        Logger.http(
          SOURCE,
          'Bureau returned HTTP ' + status + ' for ' + maskedDocument,
          status,
          'attempt=' +
            attempt +
            ' body=' +
            String.valueOf(response.getBody()).left(500)
        );
        lastError = newException(
          'Bureau returned HTTP ' + status + '.',
          status,
          retryable
        );
        if (!retryable) {
          break;
        }
      } catch (CalloutException timeoutOrNetwork) {
        Logger.http(
          SOURCE,
          'Callout failed for ' + maskedDocument,
          null,
          timeoutOrNetwork.getMessage()
        );
        lastError = newException(
          'Bureau unreachable: ' + timeoutOrNetwork.getMessage(),
          null,
          true
        );
      }
    }
    throw lastError;
  }

  private BureauScore parse(HttpResponse response) {
    BureauScore result;
    try {
      result = (BureauScore) JSON.deserialize(
        response.getBody(),
        BureauScore.class
      );
    } catch (JSONException malformed) {
      throw newException(
        'Malformed bureau response.',
        response.getStatusCode(),
        false
      );
    }
    if (
      result == null ||
      result.score == null ||
      result.score < 0 ||
      result.score > 1000
    ) {
      throw newException(
        'Bureau response without a valid score.',
        response.getStatusCode(),
        false
      );
    }
    return result;
  }

  private static CreditBureauException newException(
    String message,
    Integer statusCode,
    Boolean retryable
  ) {
    CreditBureauException error = new CreditBureauException(message);
    error.statusCode = statusCode;
    error.retryable = retryable;
    return error;
  }

  /** @description Bureau failure; `retryable` tells the caller whether to reschedule. */
  public class CreditBureauException extends Exception {
    public Integer statusCode;
    public Boolean retryable = false;
  }
}
