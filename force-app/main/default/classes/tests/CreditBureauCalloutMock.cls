/**
 * @description Configurable `HttpCalloutMock` for the credit bureau. Responses
 * are served in sequence (to test retries) and the last one repeats.
 * A response with status 0 simulates a timeout (throws CalloutException).
 * @group Tests
 */
@IsTest
public class CreditBureauCalloutMock implements HttpCalloutMock {
  private final List<Integer> statuses;
  private final List<String> bodies;
  public Integer callCount = 0;
  public HttpRequest lastRequest;

  /** @description Mock with a sequence. @param statuses Status codes. @param bodies Bodies. */
  public CreditBureauCalloutMock(List<Integer> statuses, List<String> bodies) {
    this.statuses = statuses;
    this.bodies = bodies;
  }

  /** @description Always returns a valid score. @param score Score. @return Mock. */
  public static CreditBureauCalloutMock success(Integer score) {
    return new CreditBureauCalloutMock(
      new List<Integer>{ 200 },
      new List<String>{ scoreBody(score) }
    );
  }

  /** @description JSON body for a score. @param score Score. @return Body. */
  public static String scoreBody(Integer score) {
    return JSON.serialize(
      new Map<String, Object>{
        'score' => score,
        'riskTier' => score >= 700 ? 'A' : score >= 550 ? 'C' : 'D',
        'reference' => 'BUR-TEST-1',
        'reportedMonthlyDebt' => 500
      }
    );
  }

  /** @description Serves the next response. @param request Request. @return Response. */
  public HttpResponse respond(HttpRequest request) {
    lastRequest = request;
    Integer index = Math.min(callCount, statuses.size() - 1);
    callCount++;
    if (statuses[index] == 0) {
      throw new CalloutException('Read timed out');
    }
    HttpResponse response = new HttpResponse();
    response.setStatusCode(statuses[index]);
    response.setHeader('Content-Type', 'application/json');
    response.setBody(bodies[Math.min(index, bodies.size() - 1)]);
    return response;
  }
}
