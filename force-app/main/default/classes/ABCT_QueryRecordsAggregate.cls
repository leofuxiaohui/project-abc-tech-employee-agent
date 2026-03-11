public class ABCT_QueryRecordsAggregate {
    public class Request {
        @InvocableVariable(label='Query' required=true)
        public String query;
    }
    public class Response {
        @InvocableVariable(label='Result')
        public String result;
    }
    @InvocableMethod(label='Query Records With Aggregate' description='Executes a SOQL aggregate query and returns the results as JSON.')
    public static List<Response> execute(List<Request> requests) {
        Response resp = new Response();
        try {
            String soql = requests[0].query;
            List<AggregateResult> aggResults = Database.query(soql);
            List<Map<String, Object>> results = new List<Map<String, Object>>();
            for (AggregateResult ar : aggResults) {
                results.add(ar.getPopulatedFieldsAsMap());
            }
            resp.result = JSON.serialize(results);
        } catch (Exception e) {
            resp.result = '{"error": "' + String.escapeSingleQuotes(e.getMessage()) + '"}';
        }
        return new List<Response>{resp};
    }
}
