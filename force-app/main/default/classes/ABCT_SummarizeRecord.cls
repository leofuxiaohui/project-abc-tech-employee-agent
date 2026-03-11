public class ABCT_SummarizeRecord {
    public class Request {
        @InvocableVariable(label='Record Id' required=true)
        public String recordId;
    }
    public class Response {
        @InvocableVariable(label='Record Summary')
        public String recordSummary;
    }
    @InvocableMethod(label='Summarize Record' description='Retrieves all fields for a record to be summarized by the agent.')
    public static List<Response> execute(List<Request> requests) {
        // Delegate to GetRecordDetails — the agent LLM will summarize the result
        ABCT_GetRecordDetails.Request detailReq = new ABCT_GetRecordDetails.Request();
        detailReq.recordId = requests[0].recordId;
        List<ABCT_GetRecordDetails.Response> detailResp = ABCT_GetRecordDetails.execute(
            new List<ABCT_GetRecordDetails.Request>{detailReq}
        );
        Response resp = new Response();
        resp.recordSummary = detailResp[0].snapshot;
        return new List<Response>{resp};
    }
}
