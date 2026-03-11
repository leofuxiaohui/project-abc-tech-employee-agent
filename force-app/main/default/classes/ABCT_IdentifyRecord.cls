public class ABCT_IdentifyRecord {
    public class Request {
        @InvocableVariable(label='Record Name' required=true)
        public String recordName;
    }
    public class Response {
        @InvocableVariable(label='Search Results')
        public String searchResults;
    }
    @InvocableMethod(label='Identify Record' description='Identifies a record by name using search.')
    public static List<Response> execute(List<Request> requests) {
        String searchTerm = String.escapeSingleQuotes(requests[0].recordName);
        List<List<SObject>> soslResults = [
            FIND :searchTerm IN NAME FIELDS RETURNING
                Lead(Id, Name, Phone, Email, Company, Status, LeadSource),
                Contact(Id, Name, Phone, Email, AccountId, Account.Name),
                Account(Id, Name, Phone, Industry, Type),
                Opportunity(Id, Name, StageName, Amount, CloseDate, Account.Name)
            LIMIT 20
        ];
        List<Map<String, Object>> matches = new List<Map<String, Object>>();
        String[] objectNames = new String[]{'Lead', 'Contact', 'Account', 'Opportunity'};
        for (Integer i = 0; i < soslResults.size(); i++) {
            for (SObject rec : soslResults[i]) {
                Map<String, Object> m = new Map<String, Object>();
                m.put('objectType', objectNames[i]);
                m.put('recordId', rec.Id);
                m.put('name', rec.get('Name'));
                matches.add(m);
            }
        }
        Response resp = new Response();
        resp.searchResults = JSON.serialize(matches);
        return new List<Response>{resp};
    }
}
