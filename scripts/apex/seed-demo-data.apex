// Demo data for a scratch org: sf apex run --file scripts/apex/seed-demo-data.apex
List<Customer__c> customers = new List<Customer__c>{
    new Customer__c(Name = 'Ana Example', Document_Number__c = '11122233344', Email__c = 'ana@example.com', Monthly_Income__c = 12000, Monthly_Debt__c = 800, Credit_Score__c = 810),
    new Customer__c(Name = 'Bruno Example', Document_Number__c = '55566677788', Email__c = 'bruno@example.com', Monthly_Income__c = 4500, Monthly_Debt__c = 1200, Credit_Score__c = 640),
    new Customer__c(Name = 'Carla Example Ltda', Document_Number__c = '12345678000199', Email__c = 'carla@example.com', Monthly_Income__c = 60000, Monthly_Debt__c = 5000, Credit_Score__c = 720)
};
insert customers;
insert new List<Loan_Application__c>{
    new Loan_Application__c(Customer__c = customers[0].Id, Requested_Amount__c = 30000, Term_Months__c = 24, Purpose__c = 'Vehicle'),
    new Loan_Application__c(Customer__c = customers[1].Id, Requested_Amount__c = 15000, Term_Months__c = 36, Amortization_Method__c = 'SAC', Purpose__c = 'Debt Consolidation'),
    new Loan_Application__c(Customer__c = customers[2].Id, Requested_Amount__c = 250000, Term_Months__c = 60, Purpose__c = 'Working Capital')
};
System.debug('Demo data created.');
