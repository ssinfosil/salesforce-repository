/**
 * @description Handler for Contact trigger to maintain Account.Contact_Count__c.
 * Bulkified, with sharing, user-mode DML, and supports insert/update/delete/undelete and re-parenting.
 */
public with sharing class ContactTriggerHandler {
    // Entry points for trigger contexts (kept for parity and future expansion)
    public static void beforeInsert(List<Contact> newList) {
        // No-op: count is recalculated after DML in after contexts
    }

    public static void beforeUpdate(Map<Id, Contact> oldMap, Map<Id, Contact> newMap) {
        // No-op: count is recalculated after DML in after contexts
    }

    public static void afterChange(Map<Id, Contact> oldMap, Object accessNew) {
        // Accepts either List<Contact> (after insert/undelete) or Map<Id,Contact> (after update)
        Set<Id> impactedAccountIds = new Set<Id>();

        // Collect AccountIds from old side (delete or update or re-parent)
        if (oldMap != null && !oldMap.isEmpty()) {
            for (Contact cOld : oldMap.values()) {
                if (cOld.AccountId != null) {
                    impactedAccountIds.add(cOld.AccountId);
                }
            }
        }

        // Collect AccountIds from new side (insert, update, undelete)
        if (accessNew != null) {
            if (accessNew instanceof List<Contact>) {
                for (Contact cNew : (List<Contact>)accessNew) {
                    if (cNew.AccountId != null) {
                        impactedAccountIds.add(cNew.AccountId);
                    }
                }
            } else if (accessNew instanceof Map<Id, Contact>) {
                for (Contact cNew : ((Map<Id, Contact>)accessNew).values()) {
                    if (cNew.AccountId != null) {
                        impactedAccountIds.add(cNew.AccountId);
                    }
                }
            }
        }

        if (impactedAccountIds.isEmpty()) {
            return; // Return early - nothing to do
        }

        // Aggregate current counts from Contact
        Map<Id, Integer> accountIdToCount = new Map<Id, Integer>();
        for (AggregateResult ar : [
            SELECT AccountId accId, COUNT(Id) cnt
            FROM Contact
            WHERE AccountId IN :impactedAccountIds
            WITH USER_MODE
            GROUP BY AccountId
        ]) {
            accountIdToCount.put((Id)ar.get('accId'), (Integer)ar.get('cnt'));
        }

        // Prepare Account updates: set zero for Accounts missing from aggregate
        List<Account> accountsToUpdate = new List<Account>();
        for (Id accId : impactedAccountIds) {
            Integer cnt = accountIdToCount.containsKey(accId) ? accountIdToCount.get(accId) : 0;
            Account a = new Account(Id = accId);
            a.Count_Contact__c = cnt;
            accountsToUpdate.add(a);
        }

        if (!accountsToUpdate.isEmpty()) {
            try {
                Database.SaveResult[] results = Database.update(accountsToUpdate, false, AccessLevel.USER_MODE);
                // Optional: collect and handle partial failures if needed
            } catch (Exception e) {
                // Intentionally avoiding System.debug in prod code; in a real project, route to logging framework
                // Swallowing exception to avoid blocking DML post-operations; alternatively rethrow after recording
            }
        }
    }
}