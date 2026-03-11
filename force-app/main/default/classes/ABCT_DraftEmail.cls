public class ABCT_DraftEmail {
    public class Request {
        @InvocableVariable(label='User Input' required=true)
        public String userInput;
    }
    public class Response {
        @InvocableVariable(label='Generated Email')
        public String generatedEmail;
    }
    @InvocableMethod(label='Draft Email' description='Drafts or revises an email based on user input.')
    public static List<Response> execute(List<Request> requests) {
        String userInput = requests[0].userInput;
        Response resp = new Response();
        try {
            // Search for recipient mentions in Contact and Lead
            String searchTerm = String.escapeSingleQuotes(userInput);
            List<Map<String, Object>> recipients = new List<Map<String, Object>>();

            try {
                List<List<SObject>> soslResults = [
                    FIND :searchTerm IN NAME FIELDS RETURNING
                        Contact(Id, Name, Email),
                        Lead(Id, Name, Email)
                    LIMIT 10
                ];
                for (Integer i = 0; i < soslResults.size(); i++) {
                    String objType = i == 0 ? 'Contact' : 'Lead';
                    for (SObject rec : soslResults[i]) {
                        Map<String, Object> r = new Map<String, Object>();
                        r.put('objectType', objType);
                        r.put('recordId', rec.Id);
                        r.put('name', rec.get('Name'));
                        r.put('email', rec.get('Email'));
                        recipients.add(r);
                    }
                }
            } catch (Exception soslEx) {
                // SOSL failure is non-fatal; proceed without recipient data
            }

            Map<String, Object> result = new Map<String, Object>();
            result.put('userInstructions', userInput);
            result.put('recipients', recipients);
            result.put('instruction', 'Based on the user instructions and recipient information provided, compose a professional email. Include a subject line, greeting, body, and sign-off.');
            resp.generatedEmail = JSON.serialize(result);
        } catch (Exception ex) {
            resp.generatedEmail = '{"error": "' + ex.getMessage().replace('"', '\\"') + '"}';
        }
        return new List<Response>{resp};
    }
}
