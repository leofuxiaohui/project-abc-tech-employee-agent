public class ABCT_AnswerWithKnowledge {
    public class Request {
        @InvocableVariable(label='Query' required=true)
        public String query;
    }
    public class Response {
        @InvocableVariable(label='Knowledge Summary')
        public String knowledgeSummary;
    }
    @InvocableMethod(label='Answer With Knowledge' description='Searches knowledge articles and returns a summarized answer.')
    public static List<Response> execute(List<Request> requests) {
        String query = requests[0].query;
        Response resp = new Response();
        try {
            String searchTerm = String.escapeSingleQuotes(query);
            List<Map<String, Object>> articles = new List<Map<String, Object>>();

            // Try KnowledgeArticleVersion first
            try {
                List<List<SObject>> soslResults = [
                    FIND :searchTerm IN ALL FIELDS RETURNING
                        KnowledgeArticleVersion(Id, Title, Summary
                            WHERE PublishStatus = 'Online' AND Language = 'en_US')
                    LIMIT 10
                ];
                for (SObject rec : soslResults[0]) {
                    Map<String, Object> m = new Map<String, Object>();
                    m.put('id', rec.Id);
                    m.put('title', rec.get('Title'));
                    m.put('summary', rec.get('Summary'));
                    articles.add(m);
                }
            } catch (Exception kavEx) {
                // KnowledgeArticleVersion not available, try Knowledge__kav
                try {
                    List<List<SObject>> soslResults = [
                        FIND :searchTerm IN ALL FIELDS RETURNING
                            Knowledge__kav(Id, Title, Summary
                                WHERE PublishStatus = 'Online' AND Language = 'en_US')
                        LIMIT 10
                    ];
                    for (SObject rec : soslResults[0]) {
                        Map<String, Object> m = new Map<String, Object>();
                        m.put('id', rec.Id);
                        m.put('title', rec.get('Title'));
                        m.put('summary', rec.get('Summary'));
                        articles.add(m);
                    }
                } catch (Exception kavFallbackEx) {
                    // Knowledge not enabled or object not available
                }
            }

            if (articles.isEmpty()) {
                Map<String, Object> noResults = new Map<String, Object>();
                noResults.put('message', 'No knowledge articles found matching the query: ' + query);
                noResults.put('instruction', 'Let the user know that no knowledge articles were found. If you have general knowledge about the topic, you may share it with a disclaimer that it is not from the official knowledge base.');
                resp.knowledgeSummary = JSON.serialize(noResults);
            } else {
                resp.knowledgeSummary = JSON.serialize(articles);
            }
        } catch (Exception ex) {
            resp.knowledgeSummary = '{"error": "' + ex.getMessage().replace('"', '\\"') + '"}';
        }
        return new List<Response>{resp};
    }
}
