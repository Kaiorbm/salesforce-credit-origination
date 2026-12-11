/**
 * @description Domain logic for `Loan_Application__c`: defaults, the status
 * state machine and lifecycle stamps. Works on in-memory records only (no
 * SOQL/DML), so it can be called from before-triggers and unit tested fast.
 * @group Domain
 */
public inherited sharing class LoanApplications {
  public static final String STATUS_DRAFT = 'Draft';
  public static final String STATUS_SUBMITTED = 'Submitted';
  public static final String STATUS_UNDER_ANALYSIS = 'Under Analysis';
  public static final String STATUS_APPROVED = 'Approved';
  public static final String STATUS_REJECTED = 'Rejected';
  public static final String STATUS_DISBURSED = 'Disbursed';
  public static final String STATUS_CANCELLED = 'Cancelled';

  /** @description Allowed transitions: from status => set of target statuses. */
  @TestVisible
  private static final Map<String, Set<String>> ALLOWED_TRANSITIONS = new Map<String, Set<String>>{
    STATUS_DRAFT => new Set<String>{ STATUS_SUBMITTED, STATUS_CANCELLED },
    STATUS_SUBMITTED => new Set<String>{
      STATUS_UNDER_ANALYSIS,
      STATUS_APPROVED,
      STATUS_REJECTED,
      STATUS_CANCELLED
    },
    STATUS_UNDER_ANALYSIS => new Set<String>{
      STATUS_APPROVED,
      STATUS_REJECTED,
      STATUS_CANCELLED
    },
    STATUS_APPROVED => new Set<String>{ STATUS_DISBURSED, STATUS_CANCELLED },
    STATUS_REJECTED => new Set<String>(),
    STATUS_DISBURSED => new Set<String>(),
    STATUS_CANCELLED => new Set<String>()
  };

  private final List<Loan_Application__c> records;

  /** @description Wraps records. @param records Applications. */
  public LoanApplications(List<Loan_Application__c> records) {
    this.records = records;
  }

  /** @description A status change detected in an update. */
  public class StatusChange {
    public final Loan_Application__c record;
    public final String oldStatus;
    public final String newStatus;

    /** @description Constructor. @param record Record. @param oldStatus Old. @param newStatus New. */
    public StatusChange(
      Loan_Application__c record,
      String oldStatus,
      String newStatus
    ) {
      this.record = record;
      this.oldStatus = oldStatus;
      this.newStatus = newStatus;
    }
  }

  /**
   * @description Before insert: status, method and rate defaults.
   * @param policy Active credit policy (for the default rate).
   */
  public void applyDefaults(Credit_Policy__mdt policy) {
    for (Loan_Application__c record : records) {
      if (String.isBlank(record.Status__c)) {
        record.Status__c = STATUS_DRAFT;
      }
      if (String.isBlank(record.Amortization_Method__c)) {
        record.Amortization_Method__c = AmortizationCalculator.METHOD_PRICE;
      }
      if (record.Monthly_Interest_Rate__c == null && policy != null) {
        record.Monthly_Interest_Rate__c = policy.Default_Monthly_Rate__c;
      }
    }
  }

  /**
   * @description Inserts may only start in Draft or Submitted (API channel).
   * Users with `Bypass_Validation_Rules` (data migration) are exempt.
   */
  public void validateInitialStatus() {
    if (isBypassed()) {
      return;
    }
    for (Loan_Application__c record : records) {
      if (
        record.Status__c != STATUS_DRAFT &&
        record.Status__c != STATUS_SUBMITTED
      ) {
        record.addError(
          Loan_Application__c.Status__c,
          'New applications must start as Draft or Submitted.'
        );
      }
    }
  }

  /**
   * @description Before update: rejects transitions not in the state machine.
   * @param oldMap Trigger.oldMap.
   */
  public void validateStatusTransitions(Map<Id, SObject> oldMap) {
    if (isBypassed()) {
      return;
    }
    for (StatusChange change : getStatusChanges(oldMap)) {
      if (!isTransitionAllowed(change.oldStatus, change.newStatus)) {
        change.record.addError(
          Loan_Application__c.Status__c,
          'Invalid status transition: ' +
            change.oldStatus +
            ' -> ' +
            change.newStatus +
            '.'
        );
      }
    }
  }

  /**
   * @description Stamps Submitted_On__c / Disbursed_On__c on the relevant transitions.
   * @param oldMap Trigger.oldMap (null on insert).
   */
  public void stampLifecycleDates(Map<Id, SObject> oldMap) {
    for (Loan_Application__c record : records) {
      String oldStatus = oldMap == null
        ? null
        : ((Loan_Application__c) oldMap.get(record.Id)).Status__c;
      if (record.Status__c == oldStatus) {
        continue;
      }
      if (
        record.Status__c == STATUS_SUBMITTED &&
        record.Submitted_On__c == null
      ) {
        record.Submitted_On__c = System.now();
      }
      if (
        record.Status__c == STATUS_DISBURSED &&
        record.Disbursed_On__c == null
      ) {
        record.Disbursed_On__c = System.today();
      }
    }
  }

  /**
   * @description Records whose status changed in this update.
   * @param oldMap Trigger.oldMap.
   * @return Changes.
   */
  public List<StatusChange> getStatusChanges(Map<Id, SObject> oldMap) {
    List<StatusChange> changes = new List<StatusChange>();
    for (Loan_Application__c record : records) {
      Loan_Application__c old = (Loan_Application__c) oldMap.get(record.Id);
      if (old != null && old.Status__c != record.Status__c) {
        changes.add(new StatusChange(record, old.Status__c, record.Status__c));
      }
    }
    return changes;
  }

  /**
   * @description State machine check.
   * @param fromStatus Current status.
   * @param toStatus   Target status.
   * @return True when allowed.
   */
  public static Boolean isTransitionAllowed(
    String fromStatus,
    String toStatus
  ) {
    Set<String> targets = ALLOWED_TRANSITIONS.get(fromStatus);
    return targets != null && targets.contains(toStatus);
  }

  private static Boolean isBypassed() {
    return FeatureManagement.checkPermission('Bypass_Validation_Rules');
  }
}
