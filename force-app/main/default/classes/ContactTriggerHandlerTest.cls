@IsTest(testFor='ApexClass:ContactTriggerHandler, ApexTrigger:ContactTrigger')
private class ContactTriggerHandlerTest {
    @TestSetup
    static void setupData() {
        List<Account> accts = new List<Account>{
            new Account(Name = 'Acme A', Count_Contact__c = 0),
            new Account(Name = 'Acme B', Count_Contact__c = 0)
        };
        insert accts;

        // Seed a couple of contacts on Acme A
        insert new List<Contact>{
            new Contact(LastName = 'Alpha', AccountId = accts[0].Id),
            new Contact(LastName = 'Beta', AccountId = accts[0].Id)
        };
    }

    @IsTest
    static void testInsertIncreasesCount() {
        List<Account> accts = [SELECT Id, Count_Contact__c FROM Account WHERE Name IN ('Acme A','Acme B') ORDER BY Name];
        Account a = accts[0]; // Acme A
        Account b = accts[1]; // Acme B

        // StartTest to separate governor scopes and ensure trigger runs within test window
        Test.startTest();
        insert new Contact(LastName = 'Gamma', AccountId = a.Id);
        Test.stopTest();

        // Requery to assert final values
        accts = [SELECT Id, Count_Contact__c FROM Account WHERE Id IN :new Set<Id>{a.Id,b.Id} ORDER BY Id];
        Map<Id, Account> acctMap = new Map<Id, Account>(accts);

        System.assertEquals(3, (Integer)acctMap.get(a.Id).Count_Contact__c, 'Acme A should have 3 contacts after insert');
        System.assertEquals(0, (Integer)acctMap.get(b.Id).Count_Contact__c, 'Acme B should have 0 contacts initially');
    }

    @IsTest
    static void testUpdateReparentAdjustsBoth() {
        Account a = [SELECT Id, Name FROM Account WHERE Name = 'Acme A' LIMIT 1];
        Account b = [SELECT Id, Name FROM Account WHERE Name = 'Acme B' LIMIT 1];
        Contact c = [SELECT Id, LastName, AccountId FROM Contact WHERE AccountId = :a.Id LIMIT 1];

        Test.startTest();
        c.AccountId = b.Id; // re-parent from A to B
        update c;
        Test.stopTest();

        Map<Id, Account> afterMap = new Map<Id, Account>([
            SELECT Id, Count_Contact__c FROM Account WHERE Id IN :new Set<Id>{a.Id, b.Id}
        ]);

        // Originally Acme A had 2 from setup; after moving one to B => A:1, B:1
        System.assertEquals(1, (Integer)afterMap.get(a.Id).Count_Contact__c, 'Acme A should decrement to 1 after reparent');
        System.assertEquals(1, (Integer)afterMap.get(b.Id).Count_Contact__c, 'Acme B should increment to 1 after reparent');
    }

    @IsTest
    static void testDeleteDecreasesCount() {
        Account a = [SELECT Id, Name FROM Account WHERE Name = 'Acme A' LIMIT 1];
        // Ensure there is at least one contact to delete on A
        List<Contact> onA = [SELECT Id, AccountId FROM Contact WHERE AccountId = :a.Id LIMIT 1];
        System.assert(!onA.isEmpty(), 'Expected at least one contact on Acme A');

        Test.startTest();
        delete onA[0];
        Test.stopTest();

        Integer countAfter = (Integer)[SELECT Count_Contact__c FROM Account WHERE Id = :a.Id].Count_Contact__c;
        // From setup A had 2; after delete of one -> 1
        System.assertEquals(1, countAfter, 'Acme A should have decremented contact count after delete');
    }

    @IsTest
    static void testUndeleteIncreasesCountBack() {
        Account a = [SELECT Id, Name FROM Account WHERE Name = 'Acme A' LIMIT 1];
        Contact victim = [SELECT Id, AccountId FROM Contact WHERE AccountId = :a.Id LIMIT 1];

        Test.startTest();
        delete victim;
        undelete victim;
        Test.stopTest();

        Integer countAfter = (Integer)[SELECT Count_Contact__c FROM Account WHERE Id = :a.Id].Count_Contact__c;
        // After delete + undelete, count should return to original (2 from setup)
        System.assertEquals(2, countAfter, 'Acme A contact count should restore after undelete');
    }

    @IsTest
    static void testBulkOperationsRemainAccurate() {
        Account a = [SELECT Id, Name FROM Account WHERE Name = 'Acme A' LIMIT 1];
        Account b = [SELECT Id, Name FROM Account WHERE Name = 'Acme B' LIMIT 1];

        // Insert 5 contacts on B in bulk
        List<Contact> newOnB = new List<Contact>();
        for (Integer i = 0; i < 5; i++) {
            newOnB.add(new Contact(LastName = 'Bulk-' + i, AccountId = b.Id));
        }

        // Move 1 contact from A to B and create 1 new on A in same transaction
        Contact moveFromA = [SELECT Id, AccountId FROM Contact WHERE AccountId = :a.Id LIMIT 1];
        Contact createOnA = new Contact(LastName = 'NewOnA', AccountId = a.Id);

        Test.startTest();
        insert newOnB; // +5 on B
        moveFromA.AccountId = b.Id; // A -1, B +1
        update moveFromA;
        insert createOnA; // A +1
        Test.stopTest();

        Map<Id, Account> afterMap = new Map<Id, Account>([
            SELECT Id, Count_Contact__c FROM Account WHERE Id IN :new Set<Id>{a.Id, b.Id}
        ]);

        // From setup: A=2. After moving one to B (A->1) and inserting one more on A (A->2)
        System.assertEquals(2, (Integer)afterMap.get(a.Id).Count_Contact__c, 'Acme A should net to 2 after mixed bulk ops');

        // B from setup: 0. +5 inserted +1 reparent => 6
        System.assertEquals(6, (Integer)afterMap.get(b.Id).Count_Contact__c, 'Acme B should be 6 after bulk ops');
    }
}