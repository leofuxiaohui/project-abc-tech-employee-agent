public class ABCT_ExtractFieldValues {
    public class Request {
        @InvocableVariable(label='Record Id' required=true)
        public String recordId;
        @InvocableVariable(label='Object Type' required=true)
        public String objectType;
        @InvocableVariable(label='User Input' required=true)
        public String userInput;
    }
    public class Response {
        @InvocableVariable(label='Record Details')
        public String recordDetails;
    }
    @InvocableMethod(label='Extract Field Values' description='Returns current field values for a record, along with the user input for update context.')
    public static List<Response> execute(List<Request> requests) {
        Response resp = new Response();
        try {
            String recordId = requests[0].recordId;
            String objectType = requests[0].objectType;
            String userInput = requests[0].userInput;

            // Get accessible writable fields
            Schema.SObjectType sObjType = Schema.getGlobalDescribe().get(objectType);
            Map<String, Schema.SObjectField> fieldMap = sObjType.getDescribe().fields.getMap();
            List<String> fieldNames = new List<String>();
            for (String fieldName : fieldMap.keySet()) {
                Schema.DescribeFieldResult dfr = fieldMap.get(fieldName).getDescribe();
                if (dfr.isAccessible()) {
                    fieldNames.add(fieldName);
                }
            }

            String soql = 'SELECT ' + String.join(fieldNames, ', ') + ' FROM ' + objectType + ' WHERE Id = :recordId LIMIT 1';
            List<SObject> records = Database.query(soql);

            Map<String, Object> details = new Map<String, Object>();
            details.put('recordId', recordId);
            details.put('objectType', objectType);
            details.put('userInput', userInput);
            if (!records.isEmpty()) {
                Map<String, Object> fieldValues = new Map<String, Object>();
                for (String fieldName : fieldNames) {
                    Object val = records[0].get(fieldName);
                    if (val != null) {
                        fieldValues.put(fieldName, val);
                    }
                }
                details.put('currentFields', fieldValues);
            }
            resp.recordDetails = JSON.serialize(details);
        } catch (Exception e) {
            resp.recordDetails = '{"error": "' + String.escapeSingleQuotes(e.getMessage()) + '"}';
        }
        return new List<Response>{resp};
    }
}
