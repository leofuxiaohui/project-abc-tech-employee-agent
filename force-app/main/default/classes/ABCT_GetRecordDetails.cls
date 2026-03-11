public class ABCT_GetRecordDetails {
    public class Request {
        @InvocableVariable(label='Record Id' required=true)
        public String recordId;
    }
    public class Response {
        @InvocableVariable(label='Snapshot')
        public String snapshot;
    }
    @InvocableMethod(label='Get Record Details' description='Retrieves details for a specific record by Id.')
    public static List<Response> execute(List<Request> requests) {
        String recordId = requests[0].recordId;
        Id recId = Id.valueOf(recordId);
        String objectType = recId.getSObjectType().getDescribe().getName();

        // Get all accessible fields for the object
        Map<String, Schema.SObjectField> fieldMap = recId.getSObjectType().getDescribe().fields.getMap();
        List<String> fieldNames = new List<String>();
        for (String fieldName : fieldMap.keySet()) {
            Schema.DescribeFieldResult dfr = fieldMap.get(fieldName).getDescribe();
            if (dfr.isAccessible()) {
                fieldNames.add(fieldName);
            }
        }

        String soql = 'SELECT ' + String.join(fieldNames, ', ') + ' FROM ' + objectType + ' WHERE Id = :recordId LIMIT 1';
        List<SObject> records = Database.query(soql);

        Response resp = new Response();
        if (!records.isEmpty()) {
            Map<String, Object> details = new Map<String, Object>();
            details.put('objectType', objectType);
            details.put('recordId', recordId);
            Map<String, Object> fieldValues = new Map<String, Object>();
            for (String fieldName : fieldNames) {
                Object val = records[0].get(fieldName);
                if (val != null) {
                    fieldValues.put(fieldName, val);
                }
            }
            details.put('fields', fieldValues);
            resp.snapshot = JSON.serialize(details);
        } else {
            resp.snapshot = '{"error": "Record not found for Id: ' + recordId + '"}';
        }
        return new List<Response>{resp};
    }
}
