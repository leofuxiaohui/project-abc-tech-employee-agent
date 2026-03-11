public class ABCT_GetActivitiesTimeline {
    public class Request {
        @InvocableVariable(label='Record Id' required=true)
        public String recordId;
    }
    public class Response {
        @InvocableVariable(label='Activities List')
        public String activitiesList;
    }
    @InvocableMethod(label='Get Activities Timeline' description='Retrieves the activities timeline for a record.')
    public static List<Response> execute(List<Request> requests) {
        String recordId = requests[0].recordId;
        Response resp = new Response();
        try {
            List<Map<String, Object>> activities = new List<Map<String, Object>>();

            // Query Tasks
            List<Task> tasks = [
                SELECT Id, Subject, Status, Priority, ActivityDate, Description, WhoId, WhatId, Owner.Name
                FROM Task
                WHERE WhoId = :recordId OR WhatId = :recordId
                ORDER BY ActivityDate DESC NULLS LAST
                LIMIT 50
            ];
            for (Task t : tasks) {
                Map<String, Object> m = new Map<String, Object>();
                m.put('type', 'Task');
                m.put('id', t.Id);
                m.put('subject', t.Subject);
                m.put('status', t.Status);
                m.put('priority', t.Priority);
                m.put('activityDate', t.ActivityDate);
                m.put('description', t.Description);
                m.put('ownerName', t.Owner != null ? t.Owner.Name : null);
                activities.add(m);
            }

            // Query Events
            List<Event> events = [
                SELECT Id, Subject, StartDateTime, EndDateTime, Location, Description, WhoId, WhatId, Owner.Name
                FROM Event
                WHERE WhoId = :recordId OR WhatId = :recordId
                ORDER BY StartDateTime DESC
                LIMIT 50
            ];
            for (Event e : events) {
                Map<String, Object> m = new Map<String, Object>();
                m.put('type', 'Event');
                m.put('id', e.Id);
                m.put('subject', e.Subject);
                m.put('startDateTime', e.StartDateTime);
                m.put('endDateTime', e.EndDateTime);
                m.put('location', e.Location);
                m.put('description', e.Description);
                m.put('ownerName', e.Owner != null ? e.Owner.Name : null);
                activities.add(m);
            }

            if (activities.isEmpty()) {
                resp.activitiesList = '{"message": "No activities found for record ' + recordId + '"}';
            } else {
                resp.activitiesList = JSON.serialize(activities);
            }
        } catch (Exception ex) {
            resp.activitiesList = '{"error": "' + ex.getMessage().replace('"', '\\"') + '"}';
        }
        return new List<Response>{resp};
    }
}
