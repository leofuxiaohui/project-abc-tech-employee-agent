public class ABCT_UpdateRecord {
    public class Request {
        @InvocableVariable(label='Record Detail Input' required=true)
        public String recordDetailInput;
    }
    public class Response {
        @InvocableVariable(label='Record Detail Output')
        public String recordDetailOutput;
    }
    @InvocableMethod(label='Update Record' description='Updates a CRM record. Input is JSON with recordId, objectType, and fields to update.')
    public static List<Response> execute(List<Request> requests) {
        Response resp = new Response();
        try {
            Map<String, Object> input = (Map<String, Object>) JSON.deserializeUntyped(requests[0].recordDetailInput);
            String recordId = (String) input.get('recordId');
            String objectType = (String) input.get('objectType');
            Map<String, Object> fieldsToUpdate = (Map<String, Object>) input.get('fields');

            Schema.SObjectType sObjType = Schema.getGlobalDescribe().get(objectType);
            SObject record = sObjType.newSObject(Id.valueOf(recordId));
            for (String fieldName : fieldsToUpdate.keySet()) {
                record.put(fieldName, fieldsToUpdate.get(fieldName));
            }
            update record;
            resp.recordDetailOutput = '{"success": true, "recordId": "' + recordId + '", "message": "Record updated successfully."}';
        } catch (Exception e) {
            resp.recordDetailOutput = '{"success": false, "error": "' + String.escapeSingleQuotes(e.getMessage()) + '"}';
        }
        return new List<Response>{resp};
    }
}
