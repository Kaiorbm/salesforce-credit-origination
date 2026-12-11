/**
 * @description Access to the active `Credit_Policy__mdt` record. Custom
 * Metadata reads are cached and SOQL-free; a test can inject a policy.
 * @group Selectors
 */
public inherited sharing class CreditPolicySelector {
  public static final String DEFAULT_POLICY = 'Default';

  @TestVisible
  private static Credit_Policy__mdt testPolicy;

  /**
   * @description The policy in force.
   * @return Active policy.
   * @throws CreditPolicySelector.MissingPolicyException when nothing is configured.
   */
  public static Credit_Policy__mdt getActive() {
    if (testPolicy != null) {
      return testPolicy;
    }
    Credit_Policy__mdt policy = Credit_Policy__mdt.getInstance(DEFAULT_POLICY);
    if (policy == null) {
      throw new MissingPolicyException(
        'Credit_Policy__mdt "' + DEFAULT_POLICY + '" is not configured.'
      );
    }
    return policy;
  }

  /** @description Raised when no policy record exists. */
  public class MissingPolicyException extends Exception {
  }
}
