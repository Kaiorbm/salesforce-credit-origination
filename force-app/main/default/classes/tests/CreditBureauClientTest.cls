/**
 * @description Callout behaviour: success, in-transaction retry, timeouts,
 * non-retryable errors and contract validation.
 */
@IsTest
private class CreditBureauClientTest {
  @IsTest
  static void returnsParsedScoreAndSendsPiiInBody() {
    CreditBureauCalloutMock mock = CreditBureauCalloutMock.success(720);
    Test.setMock(HttpCalloutMock.class, mock);
    Test.startTest();
    CreditBureauClient.BureauScore score = new CreditBureauClient()
      .fetchScore('12345678901', 'corr-1');
    Test.stopTest();
    Assert.areEqual(720, score.score, 'Score parsed');
    Assert.areEqual('BUR-TEST-1', score.reference, 'Reference parsed');
    Assert.areEqual(
      'POST',
      mock.lastRequest.getMethod(),
      'POST keeps PII out of URLs'
    );
    Assert.isFalse(
      mock.lastRequest.getEndpoint().contains('12345678901'),
      'Document not in URL'
    );
    Assert.isTrue(
      mock.lastRequest.getEndpoint().startsWith('callout:Credit_Bureau'),
      'Named Credential'
    );
    Assert.areEqual(
      'corr-1',
      mock.lastRequest.getHeader('X-Correlation-Id'),
      'Correlation id propagated'
    );
    Assert.areEqual(1, mock.callCount, 'Single call');
  }

  @IsTest
  static void retriesTransientFailureThenSucceeds() {
    CreditBureauCalloutMock mock = new CreditBureauCalloutMock(
      new List<Integer>{ 503, 200 },
      new List<String>{
        '{"error":"busy"}',
        CreditBureauCalloutMock.scoreBody(650)
      }
    );
    Test.setMock(HttpCalloutMock.class, mock);
    Test.startTest();
    CreditBureauClient.BureauScore score = new CreditBureauClient()
      .fetchScore('12345678901', 'corr');
    Test.stopTest();
    Assert.areEqual(650, score.score, 'Second attempt succeeded');
    Assert.areEqual(2, mock.callCount, 'Retried once');
  }

  @IsTest
  static void persistentTimeoutIsRetryable() {
    CreditBureauCalloutMock mock = new CreditBureauCalloutMock(
      new List<Integer>{ 0 },
      new List<String>{ '' }
    );
    Test.setMock(HttpCalloutMock.class, mock);
    try {
      new CreditBureauClient().fetchScore('12345678901', 'corr');
      Assert.fail('Expected CreditBureauException');
    } catch (CreditBureauClient.CreditBureauException e) {
      Assert.isTrue(e.retryable, 'Timeouts are retryable by the async layer');
      Assert.areEqual(
        CreditBureauClient.MAX_ATTEMPTS,
        mock.callCount,
        'Exhausted in-transaction attempts'
      );
    }
    Assert.isTrue(Logger.pendingCount() > 0, 'Failures were logged');
  }

  @IsTest
  static void clientErrorIsNotRetried() {
    CreditBureauCalloutMock mock = new CreditBureauCalloutMock(
      new List<Integer>{ 400 },
      new List<String>{ '{"error":"bad"}' }
    );
    Test.setMock(HttpCalloutMock.class, mock);
    try {
      new CreditBureauClient().fetchScore('12345678901', 'corr');
      Assert.fail('Expected CreditBureauException');
    } catch (CreditBureauClient.CreditBureauException e) {
      Assert.isFalse(e.retryable, '4xx is permanent');
      Assert.areEqual(400, e.statusCode, 'Status kept');
      Assert.areEqual(1, mock.callCount, 'No retry on 4xx');
    }
  }

  @IsTest
  static void invalidPayloadsAreRejected() {
    Test.setMock(
      HttpCalloutMock.class,
      new CreditBureauCalloutMock(
        new List<Integer>{ 200 },
        new List<String>{ '{"score": 5000}' }
      )
    );
    try {
      new CreditBureauClient().fetchScore('12345678901', 'corr');
      Assert.fail('Expected CreditBureauException');
    } catch (CreditBureauClient.CreditBureauException e) {
      Assert.isTrue(e.getMessage().contains('valid score'), e.getMessage());
    }
    try {
      new CreditBureauClient().fetchScore(' ', 'corr');
      Assert.fail('Expected CreditBureauException');
    } catch (CreditBureauClient.CreditBureauException e) {
      Assert.isFalse(e.retryable, 'Missing document is permanent');
    }
  }

  @IsTest
  static void malformedJsonIsRejected() {
    Test.setMock(
      HttpCalloutMock.class,
      new CreditBureauCalloutMock(
        new List<Integer>{ 200 },
        new List<String>{ 'not json' }
      )
    );
    try {
      new CreditBureauClient().fetchScore('12345678901', 'corr');
      Assert.fail('Expected CreditBureauException');
    } catch (CreditBureauClient.CreditBureauException e) {
      Assert.isTrue(e.getMessage().contains('Malformed'), e.getMessage());
    }
  }
}
