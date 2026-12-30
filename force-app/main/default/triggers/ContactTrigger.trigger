trigger ContactTrigger on Contact (before insert, before update, after insert, after update, after delete, after undelete) {
    if (Trigger.isBefore) {
        if (Trigger.isInsert) {
            ContactTriggerHandler.beforeInsert(Trigger.new);
        } else if (Trigger.isUpdate) {
            ContactTriggerHandler.beforeUpdate(Trigger.oldMap, Trigger.newMap);
        }
    }
    if (Trigger.isAfter) {
        if (Trigger.isInsert) {
            ContactTriggerHandler.afterChange(null, Trigger.new);
        } else if (Trigger.isUpdate) {
            ContactTriggerHandler.afterChange(Trigger.oldMap, Trigger.newMap);
        } else if (Trigger.isDelete) {
            ContactTriggerHandler.afterChange(Trigger.oldMap, null);
        } else if (Trigger.isUndelete) {
            ContactTriggerHandler.afterChange(null, Trigger.new);
        }
    }
}