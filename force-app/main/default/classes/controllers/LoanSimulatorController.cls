/**
 * @description Apex controller of the `loanSimulator` LWC.
 * - `getSimulationParameters` is cacheable (used with @wire): product limits
 *   from the credit policy, read once and cached client-side by LDS.
 * - `createDraftApplication` is imperative (DML is never cacheable).
 * - `with sharing` + USER_MODE in the service: the component can never do
 *   more than the user could do in the standard UI.
 * - Errors become `AuraHandledException` with a user-friendly message; the
 *   technical detail is logged (Log_Event__e survives the rollback).
 * @group Controllers
 */
public with sharing class LoanSimulatorController {
  /** @description Limits and defaults for the simulator UI. */
  public class SimulationParameters {
    @AuraEnabled
    public Decimal minAmount;
    @AuraEnabled
    public Decimal maxAmount;
    @AuraEnabled
    public Integer minTermMonths;
    @AuraEnabled
    public Integer maxTermMonths;
    @AuraEnabled
    public Decimal defaultMonthlyRate;
  }

  /**
   * @description Product limits for the simulator.
   * @return Parameters.
   */
  @AuraEnabled(cacheable=true)
  public static SimulationParameters getSimulationParameters() {
    try {
      Credit_Policy__mdt policy = CreditPolicySelector.getActive();
      SimulationParameters parameters = new SimulationParameters();
      parameters.minAmount = policy.Min_Amount__c;
      parameters.maxAmount = policy.Max_Amount__c;
      parameters.minTermMonths = policy.Min_Term_Months__c.intValue();
      parameters.maxTermMonths = policy.Max_Term_Months__c.intValue();
      parameters.defaultMonthlyRate = policy.Default_Monthly_Rate__c;
      return parameters;
    } catch (Exception e) {
      // Cacheable methods cannot publish events or do DML, so no Logger here.
      throw toAuraException(
        'Simulation parameters are unavailable: ' + e.getMessage(),
        null
      );
    }
  }

  /**
   * @description Saves the simulation as a Draft application.
   * @param customerId  Customer__c id.
   * @param amount      Principal.
   * @param termMonths  Term.
   * @param monthlyRate Monthly rate (%).
   * @param method      PRICE or SAC.
   * @return New application id.
   */
  @AuraEnabled
  public static Id createDraftApplication(
    Id customerId,
    Decimal amount,
    Integer termMonths,
    Decimal monthlyRate,
    String method
  ) {
    try {
      LoanApplicationService.ApplicationInput input = new LoanApplicationService.ApplicationInput();
      input.customerId = customerId;
      input.requestedAmount = amount;
      input.termMonths = termMonths;
      input.monthlyInterestRate = monthlyRate;
      input.amortizationMethod = method;
      input.channel = 'Branch';
      return new LoanApplicationService().createApplication(input).Id;
    } catch (LoanApplicationService.ServiceException policyError) {
      throw toAuraException(policyError.getMessage(), null);
    } catch (DmlException dmlError) {
      throw toAuraException(dmlError.getDmlMessage(0), null);
    } catch (Exception e) {
      throw toAuraException(
        'Could not save the application. Please try again or contact support.',
        e
      );
    }
  }

  private static AuraHandledException toAuraException(
    String message,
    Exception cause
  ) {
    if (cause != null) {
      Logger.error('LoanSimulatorController', message, cause);
      Logger.flush();
    }
    AuraHandledException error = new AuraHandledException(message);
    error.setMessage(message);
    return error;
  }
}
