/**
 * @description Single place to build test data. Every builder returns
 * in-memory records (`build*`) or inserted ones (`create*`), with sensible
 * defaults that satisfy validation rules, so tests only state what matters.
 * @group Tests
 */
@IsTest
public class TestDataFactory {
  private static Integer documentSequence = 0;

  /** @description Policy used by tests, independent of deployed metadata. @return Policy. */
  public static Credit_Policy__mdt policy() {
    return new Credit_Policy__mdt(
      DeveloperName = 'Default',
      Min_Score__c = 700,
      Manual_Review_Min_Score__c = 550,
      Max_Debt_To_Income__c = 35,
      Max_Income_Multiple__c = 20,
      Min_Amount__c = 1000,
      Max_Amount__c = 500000,
      Min_Term_Months__c = 6,
      Max_Term_Months__c = 120,
      Default_Monthly_Rate__c = 1.99
    );
  }

  /** @description Pins the policy for the current test. */
  public static void usePolicy() {
    CreditPolicySelector.testPolicy = policy();
  }

  /** @description Unique 11-digit document. @return Document number. */
  public static String nextDocument() {
    documentSequence++;
    return String.valueOf(10000000000L + documentSequence);
  }

  /**
   * @description Syntactically valid Id that does not exist in the org.
   * @param sObjectType Type whose key prefix is used.
   * @return Fake Id.
   */
  public static Id fakeId(Schema.SObjectType sObjectType) {
    String prefix = sObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
      .getKeyPrefix();
    return Id.valueOf(prefix + '000000000001');
  }

  /** @description Customer with good credit. @return Unsaved customer. */
  public static Customer__c buildCustomer() {
    return new Customer__c(
      Name = 'Test Customer ' + documentSequence,
      Document_Number__c = nextDocument(),
      Email__c = 'customer' + documentSequence + '@example.com',
      Monthly_Income__c = 10000,
      Monthly_Debt__c = 500,
      Credit_Score__c = 800
    );
  }

  /** @description Inserted customers. @param count How many. @return Customers. */
  public static List<Customer__c> createCustomers(Integer count) {
    List<Customer__c> customers = new List<Customer__c>();
    for (Integer i = 0; i < count; i++) {
      customers.add(buildCustomer());
    }
    insert customers;
    return customers;
  }

  /** @description Draft application. @param customerId Customer. @return Unsaved application. */
  public static Loan_Application__c buildApplication(Id customerId) {
    return new Loan_Application__c(
      Customer__c = customerId,
      Requested_Amount__c = 20000,
      Term_Months__c = 24,
      Monthly_Interest_Rate__c = 1.5,
      Amortization_Method__c = 'PRICE',
      Purpose__c = 'Personal',
      Status__c = 'Draft'
    );
  }

  /**
   * @description Inserted applications, one per customer (round-robin).
   * @param customers Customers.
   * @param count     How many.
   * @return Applications.
   */
  public static List<Loan_Application__c> createApplications(
    List<Customer__c> customers,
    Integer count
  ) {
    List<Loan_Application__c> applications = new List<Loan_Application__c>();
    for (Integer i = 0; i < count; i++) {
      applications.add(
        buildApplication(customers[Math.mod(i, customers.size())].Id)
      );
    }
    insert applications;
    return applications;
  }

  /**
   * @description Moves applications through valid transitions until the target status.
   * Bypasses the status trigger side effects only where noted by callers.
   * @param applications Applications (Draft).
   * @param path         Ordered statuses to walk through.
   */
  @SuppressWarnings(
    'PMD.OperationWithLimitsInLoop'
  ) // one update per status step is the point
  public static void advance(
    List<Loan_Application__c> applications,
    List<String> path
  ) {
    for (String status : path) {
      for (Loan_Application__c application : applications) {
        application.Status__c = status;
      }
      update applications;
    }
  }

  /**
   * @description User with a permission set, for USER_MODE tests.
   * @param permissionSetName Permission set API name (null = none).
   * @return Inserted user.
   */
  public static User createUser(String permissionSetName) {
    Profile profile = [
      SELECT Id
      FROM Profile
      WHERE Name = 'Standard User'
      LIMIT 1
    ];
    String unique = String.valueOf(Crypto.getRandomInteger()).replace('-', '');
    User user = new User(
      ProfileId = profile.Id,
      Username = 'loan.user.' + unique + '@example.com.test',
      Email = 'loan.user.' + unique + '@example.com',
      LastName = 'Tester',
      Alias = unique.left(8),
      TimeZoneSidKey = 'America/Sao_Paulo',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US'
    );
    insert user;
    if (permissionSetName == null) {
      return user;
    }
    PermissionSet permissionSet = [
      SELECT Id
      FROM PermissionSet
      WHERE Name = :permissionSetName
      LIMIT 1
    ];
    insert new PermissionSetAssignment(
      AssigneeId = user.Id,
      PermissionSetId = permissionSet.Id
    );
    return user;
  }
}
