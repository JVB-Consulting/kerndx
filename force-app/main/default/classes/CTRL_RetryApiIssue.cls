// SPDX-License-Identifier: Apache-2.0
/**
 * @description Controller Class used by the retry component(s). Supports both outbound
 * retry (re-executes the API call) and inbound replay (runs the request the call kept again), and the dismiss action,
 * which closes an issue without running anything. Before any request is run again, the same checks are made (see
 * RunAgainCheck.findRefusal):
 * - Retry Issues is on, and the service accepts requests;
 * - the call did not fail permanently;
 * - for an inbound request, the call still holds an exact copy of the request;
 * - for an outbound request in which a masking rule hid a value, the real value was kept and can still be used.
 *
 * The bulk retry of issues an operator selects starts at scheduleBulkRetryOfIssues, which the Retry API Issues Flow
 * action (FLOW_RetryApiIssues) calls.
 *
 * The bulk retry's background job (FailureReplayProcessor) stops before it runs out of DML statements, queries or CPU
 * time, and hands the issues it did not reach back to the job engine, which runs them in a new job.
 *
 * When the jobs are built, every outbound request comes before every inbound one, because a job that sends calls hands
 * its inbound requests back (see launchFailureReplay).
 *
 * A resolver sees every issue through the View All Records access of the Kern API Issue Resolver permission set, but
 * holds no edit access to issues. So the one save that marks issues Resolved (markIssuesResolved) ignores record sharing
 * and object access. It runs only after the entry point has checked the Retry API Issue custom permission, and only for
 * issues whose call or replay has just succeeded, or that the user dismissed. A call or replay answered with mock data
 * did not reach the other system or the handler, so it does not count as a success, and its issue stays open.
 * The class length and size warnings are turned off on purpose: every way of running an issue again, and the checks they share,
 * belong to this controller, so the code stays here instead of moving to a new class.
 *
 * @see CTRL_RetryApiIssueBulkRetry_TEST
 * @see CTRL_RetryApiIssue_TEST
 *
 * @author Jason van Beukering
 *
 * @group Controllers
 *
 * @date February 2026, December 2026
 */
@SuppressWarnings('PMD.CognitiveComplexity, PMD.CyclomaticComplexity, PMD.ExcessiveClassLength, PMD.NcssTypeCount')
public inherited sharing class CTRL_RetryApiIssue
{
	/**
	 * @description The API name of the Retry API Issue custom permission. Every way of running a failed call again from an
	 * issue checks it for the running user: the Retry action, the resolve action and the bulk retry.
	 */
	public static final String RETRY_API_ISSUE_CUSTOM_PERMISSION_NAME = 'RetryApiIssue';

	/**
	 * @description The API name of the Kern API Issue Resolver permission set, which grants the Retry API Issue custom
	 * permission with read access to API issues and API calls. The package ships it assigned to nobody.
	 */
	public static final String API_ISSUE_RESOLVER_PERMISSION_SET_NAME = 'ApiIssueResolver';

	/**
	 * @description Why a bulk retry was refused, as both warnings in the log say it: the permission by its label and by its
	 * API name.
	 */
	private static final String MISSING_PERMISSION_REASON =
			'the running user does not hold the Retry API Issue custom permission (' + RETRY_API_ISSUE_CUSTOM_PERMISSION_NAME + ')';

	/**
	 * @description How many DML statements a bulk retry job keeps back for the work it does after its last replay. After
	 * its replays the job only writes its log entries.
	 *
	 * Measured, that work used no DML statement: a log entry is published at once and counts against a limit of its own.
	 * Twice the measured amount is 0, and the job never keeps back fewer than 10, so it keeps back 10.
	 */
	private static final Integer DML_STATEMENT_RESERVE = 10;

	/**
	 * @description How many queries a bulk retry job keeps back for the work it does after its last replay, which is
	 * writing its log entries.
	 *
	 * Measured, that work used no query; the first log entry of a transaction reads its settings with one query. Twice
	 * that is 2, and the job never keeps back fewer than 5, so it keeps back 5.
	 */
	private static final Integer QUERY_RESERVE = 5;

	/**
	 * @description How much CPU time, in milliseconds, a bulk retry job keeps back for the work it does after its last
	 * replay, which is writing its log entries.
	 *
	 * Measured, that work used at most 59 ms, and five log entries used at most 117 ms. Twice that is at most 234 ms, and
	 * the job never keeps back less than 2,000 ms, so it keeps back 2,000 ms.
	 */
	private static final Integer CPU_TIME_RESERVE_MILLISECONDS = 2000;

	/**
	 * @description The words that follow the count of issues a bulk retry job hands back to the job engine, which runs
	 * them in a new job. The reason follows them.
	 */
	private static final String CONTINUE_IN_A_NEW_JOB = ' API issue(s) continue in a new job: ';

	/**
	 * @description Why a bulk retry job that sent outbound calls hands back its inbound issues. A replay saves data and can
	 * fail the job, and a failed job would undo the record of a call that already left the org.
	 */
	private static final String SENT_CALLS_REASON = 'this job sent outbound calls, and a job that sent calls replays no inbound request';

	/**
	 * @description Why a bulk retry job stops before a replay when too few DML statements are left.
	 */
	private static final String DML_STATEMENTS_REASON = 'too few DML statements are left in this job for another replay';

	/**
	 * @description Why a bulk retry job stops before a replay when too few queries are left.
	 */
	private static final String QUERIES_REASON = 'too few queries are left in this job for another replay';

	/**
	 * @description Why a bulk retry job stops before a replay when too little CPU time is left.
	 */
	private static final String CPU_TIME_REASON = 'too little CPU time is left in this job for another replay';

	/**
	 * @description Why a bulk retry job stops before a replay when it can make no more callouts.
	 */
	private static final String CALLOUTS_REASON = 'this job can make no more callouts';

	/**
	 * @description The words that follow the count of inbound issues of a failed bulk retry job that run again.
	 */
	private static final String RUN_AGAIN_MESSAGE = ' inbound API issue(s) of a failed job run again, each in a new job of its own';

	/**
	 * @description Checks whether the running user holds the Retry API Issue custom permission, through a permission set or
	 * a profile. The Retry action, the resolve action and the bulk retry all ask this one check.
	 *
	 * @return True when the running user holds it, false when not.
	 */
	public static Boolean hasRetryPermission()
	{
		return SEL_CustomPermission.hasPackagePermission(UserInfo.getUserId(), RETRY_API_ISSUE_CUSTOM_PERMISSION_NAME);
	}

	/**
	 * @description Builds the answer a user without the Retry API Issue permission gets when asking to run an issue again:
	 * not successful, with the labelled line naming the permission and the set that grants it. A dismiss has its own line.
	 *
	 * @return The refusal.
	 */
	private static DTO_Response refuseWithoutPermission()
	{
		return refuse(System.Label.RetryApiIssue_PermissionRequired);
	}

	/**
	 * @description Builds the answer a user gets when the issue they asked about cannot be read: they cannot see it (API
	 * issues are private, and they do not hold View All Records on them), or it no longer exists. Not successful, with the
	 * labelled line that says so and what to ask an administrator for.
	 *
	 * @return The refusal.
	 */
	private static DTO_Response refuseIssueNotVisible()
	{
		return refuse(System.Label.RetryApiIssue_IssueNotVisible);
	}

	/**
	 * @description Builds a refusal: not successful, with the given message.
	 *
	 * @param message The message the user sees
	 *
	 * @return The refusal.
	 */
	private static DTO_Response refuse(String message)
	{
		DTO_Response dtoResponse = new DTO_Response();
		dtoResponse.callSuccessful = false;
		dtoResponse.errorMessage = message;
		return dtoResponse;
	}

	/**
	 * @description Runs an issue's request again: sends an outbound issue's request again, or replays an inbound issue's
	 * request. The issue's direction decides which (see runIssueAgain).
	 *
	 * @param recordId The id of the record
	 *
	 * @return DTO_Response
	 */
	@AuraEnabled
	public static DTO_Response retry(Id recordId)
	{
		return runIssueAgain(recordId);
	}

	/**
	 * @description Runs an issue's request again, for the Retry action and the resolve action. In this order:
	 *
	 * 1. A user without the Retry API Issue custom permission is refused with the labelled line.
	 * 2. When the user cannot see the issue, or it no longer exists, the labelled line says so and nothing runs.
	 * 3. The checks made before every run (see RunAgainCheck.findRefusal) refuse with their labelled line and run nothing.
	 *    They are the same checks Retry Selected and the bulk retry job make, so a request the dispatcher would refuse is
	 *    not sent only to log a second open issue.
	 * 4. An inbound issue's request is replayed (see replayInboundCall); an outbound issue's request is sent again (see
	 *    retryIssue). On success the issue is marked Resolved with the date, even when another user owns it. An answer
	 *    made of mock data is not a success: the issue stays open.
	 *
	 * @param issueId The id of the issue
	 *
	 * @return Whether the run succeeded, and the reason when it did not
	 */
	private static DTO_Response runIssueAgain(Id issueId)
	{
		if(!hasRetryPermission())
		{
			return refuseWithoutPermission();
		}

		List<ApiIssue__c> foundIssues = new SEL_ApiIssue().findByIdForRunAgain(new Set<Id> {issueId});
		if(foundIssues.isEmpty())
		{
			return refuseIssueNotVisible();
		}

		ApiIssue__c apiIssue = foundIssues.get(0);
		RunAgainCheck check = new RunAgainCheck(new List<ApiIssue__c> {apiIssue});
		String refusal = check.findRefusal(apiIssue);
		if(refusal != null)
		{
			return refuse(refusal);
		}

		return apiIssue.Direction__c == SEL_ApiCall.TYPE_INBOUND ? replayInboundCall(apiIssue, check.getStoredRequest(apiIssue)) : retryIssue(apiIssue);
	}

	/**
	 * @description Marks an issue Resolved without running its request again: for a request that cannot be run again
	 * (it failed permanently, or its call is gone), or one the user has dealt with another way. Refuses, with the labelled
	 * line, a user without the Retry API Issue custom permission, and a user who cannot see the issue, or an issue that
	 * no longer exists. The issue is marked Resolved with the date (markIssuesResolved), even when another user owns it.
	 * An issue that is not Open is already closed: nothing is saved, so its resolved date stays as it was, and the
	 * answer is a success. Nothing is sent or replayed.
	 *
	 * @param issueId The id of the issue to dismiss
	 *
	 * @return Whether the issue was marked Resolved, and the reason when it was not
	 */
	@AuraEnabled
	public static DTO_Response dismiss(Id issueId)
	{
		if(!hasRetryPermission())
		{
			return refuse(System.Label.RetryApiIssue_DismissPermissionRequired);
		}

		ApiIssue__c apiIssue = (ApiIssue__c)new SEL_ApiIssue().findById(issueId);
		if(apiIssue == null)
		{
			return refuseIssueNotVisible();
		}

		if(apiIssue.Status__c == SEL_ApiIssue.STATUS_OPEN)
		{
			markIssuesResolved(new List<ApiIssue__c> {apiIssue});
		}
		DTO_Response dtoResponse = new DTO_Response();
		dtoResponse.callSuccessful = true;
		return dtoResponse;
	}

	/**
	 * @description Sends an outbound issue's request again, for a user whose permission the caller has checked, after
	 * the checks made before every run (see RunAgainCheck.findRefusal). The new call links to the issue's call through
	 * PreviousAttempt__c. When the call succeeds, the issue is marked Resolved with the date; when it fails, the answer
	 * carries the call's error. A call answered with mock data instead of by the other system did not reach it, so the
	 * issue stays open and the answer is the labelled line that says so.
	 *
	 * @param apiIssue The outbound issue, as the running user can read it
	 *
	 * @return Whether the call succeeded, and the reason when it did not
	 */
	private static DTO_Response retryIssue(ApiIssue__c apiIssue)
	{
		API_Base handler = API_Dispatcher.execute(newRetryCall(apiIssue));
		if(!handler.result.isSuccess)
		{
			return refuse(handler.errorText);
		}
		if(handler.result.isMocked == true)
		{
			return refuse(System.Label.RetryApiIssue_AnsweredByMock);
		}

		markIssuesResolved(new List<ApiIssue__c> {apiIssue});
		DTO_Response dtoResponse = new DTO_Response();
		dtoResponse.callSuccessful = true;
		return dtoResponse;
	}

	/**
	 * @description Marks the issues Resolved, with the same date and time on each, and saves them in one update. This is
	 * the only save in the class that marks an issue Resolved. The save ignores record sharing and object access
	 * (bypassSharingInternal() and systemModeInternal()): a resolver sees every issue through View All Records but may not
	 * edit one, and the issue may belong to another user. Every caller has checked the Retry API Issue custom permission
	 * first, and passes only issues whose call or replay has just succeeded, or the issue the user dismissed.
	 *
	 * @param issues The issues to mark Resolved
	 */
	private static void markIssuesResolved(List<ApiIssue__c> issues)
	{
		Datetime resolvedDate = Datetime.now();
		for(ApiIssue__c issue : issues)
		{
			issue.Status__c = SEL_ApiIssue.STATUS_RESOLVED;
			issue.ResolvedDate__c = resolvedDate;
		}
		DML_Builder.newTransaction().systemModeInternal().bypassSharingInternal().doUpdate(issues).execute();
	}

	/**
	 * @description Builds the outbound call record that sends an issue's request again, carrying the issue's request
	 * parameters and idempotency key so the remote system can recognise a repeat. The new call links to the issue's call
	 * through PreviousAttempt__c, so the calls of one request can be followed from one to the next.
	 *
	 * The call gets the issue's three fields as they are, through SVC_EncryptedValue.copyHiddenValueFields: the request
	 * parameters, the Reusable Data Protection field and the encrypted parameters. Nothing is decrypted here.
	 *
	 * When the issue says Encrypted, its parameters are a mask and the real parameters are kept encrypted on it. The new
	 * call then says Encrypted too, and its handler reads the real parameters when it sends the call. The checks made
	 * before every run (see RunAgainCheck.findRefusal) have already refused an issue that says Masked, and an Encrypted
	 * issue whose kept value can no longer be used.
	 *
	 * @param apiIssue The outbound issue to send again, read with its Reusable Data Protection field and with its
	 * encrypted parameters loaded (see RunAgainCheck)
	 *
	 * @return The new call record, not yet saved
	 */
	private static ApiCall__c newRetryCall(ApiIssue__c apiIssue)
	{
		ApiCall__c apiCall = TST_Factory.newOutboundApiCall(apiIssue.ServiceName__c);
		apiCall.TriggeringRecordId__c = apiIssue.TriggeringRecordId__c;
		SVC_EncryptedValue.copyHiddenValueFields(apiIssue, apiCall);
		apiCall.IdempotencyKey__c = apiIssue.IdempotencyKey__c;
		apiCall.PreviousAttempt__c = apiIssue.ApiCall__c;
		return apiCall;
	}

	/**
	 * @description Unified resolve action: handles both Outbound and Inbound failures. It does what retry does (see
	 * runIssueAgain): the issue's direction decides whether its request is sent again or replayed.
	 *
	 * @param failureId The ApiIssue__c record ID to resolve
	 *
	 * @return DTO_Response
	 */
	@AuraEnabled
	public static DTO_Response resolveFailure(Id failureId)
	{
		return runIssueAgain(failureId);
	}

	/**
	 * @description Replays an inbound issue's request using the invoker, after the checks made before every run (see
	 * RunAgainCheck.findRefusal). Safe Mode is disabled so changes persist on success. On success the issue is marked
	 * Resolved with the date (markIssuesResolved), even when another user owns it. A failed replay writes no new issue,
	 * and the issue stays open. A replay answered with mock data was not processed by the handler. It writes no new issue
	 * either. The issue stays open, and the answer is the labelled line that says so. Every caller has checked the Retry
	 * API Issue custom permission first.
	 *
	 * @param apiIssue The inbound failure record to replay
	 * @param request The issue's request, read from its call or, for an issue made by hand, from its own fields
	 *
	 * @return DTO_Response with the result
	 */
	private static DTO_Response replayInboundCall(ApiIssue__c apiIssue, API_InboundInvoker.InboundRequest request)
	{
		DTO_Response dtoResponse = new DTO_Response();
		dtoResponse.callSuccessful = false;

		DTO_InvocationResult invocationResult = replayInboundRequest(apiIssue, request);

		if(invocationResult.success && invocationResult.isMockedResponse == true)
		{
			dtoResponse.errorMessage = System.Label.RetryApiIssue_ReplayAnsweredByMock;
		}
		else if(invocationResult.success)
		{
			dtoResponse.callSuccessful = true;
		}
		else
		{
			dtoResponse.errorMessage = String.isNotBlank(invocationResult.errorText)
					? invocationResult.errorText
					: System.Label.RetryApiIssue_InboundReplayFailed;
		}

		return dtoResponse;
	}

	/**
	 * @description Replays an inbound issue's request using the invoker, and marks the issue Resolved when the handler ran and
	 * succeeded. A replay answered with mock data resolves nothing. Each caller reads the result to tell the cases apart:
	 * replayInboundCall turns it into the answer the Retry action shows, and the bulk retry job counts the replays a mock
	 * answered.
	 *
	 * @param apiIssue The inbound failure record to replay
	 * @param request The issue's request, read from its call or, for an issue made by hand, from its own fields
	 *
	 * @return What the replay did, including whether a mock answered it
	 */
	private static DTO_InvocationResult replayInboundRequest(ApiIssue__c apiIssue, API_InboundInvoker.InboundRequest request)
	{
		DTO_InvocationResult invocationResult = API_InboundInvoker.replay(request, false);

		if(invocationResult.success && invocationResult.isMockedResponse != true)
		{
			markIssuesResolved(new List<ApiIssue__c> {apiIssue});
		}

		return invocationResult;
	}

	/**
	 * @description Schedules bulk retry of failures with staggered start using asynchronous processing. The open issues are
	 * grouped by the request each was logged for, and a request is skipped as a whole when the checks made before every run
	 * refuse any of its issues (see RunAgainCheck.findRefusal), for example one whose call failed permanently, or when the
	 * remote system may already have processed any of them (ExternalSystemMayHaveActed__c). These checks cover every open
	 * issue of each request, including the ones the running user cannot see. A skipped request is not handed to the job,
	 * and its issues stay open.
	 *
	 * The check of an inbound issue reads its call without the body (RequestRead.WITHOUT_BODY), because the service may
	 * have many open issues; the job reads each request whole and checks it again just before it runs it.
	 *
	 * Refuses, with a warn in the log and no job, a user without the Retry API Issue custom permission; the job checks the
	 * permission again when it runs, as the user who scheduled it.
	 *
	 * @param serviceName The service to retry failures for
	 * @param delayMinutes Minutes to delay before starting (spreads load)
	 *
	 * @return The async job ID, or null if no failures found or the user lacks the permission
	 */
	public static Id scheduleBulkRetry(String serviceName, Integer delayMinutes)
	{
		if(!hasRetryPermission())
		{
			warnBulkRetryRefused('scheduleBulkRetry');
			return null;
		}

		List<ApiIssue__c> failures = new SEL_ApiIssue().findUnresolvedByService(serviceName);
		List<ApiIssue__c> unseenIssues = findUnselectedOpenIssuesOfRequests(failures);
		List<ApiIssue__c> issuesToCheck = new List<ApiIssue__c>(failures);
		issuesToCheck.addAll(unseenIssues);

		return launchFailureReplay(selectRequestsToRetry(failures, unseenIssues, new RunAgainCheck(issuesToCheck, RequestRead.WITHOUT_BODY)), delayMinutes);
	}

	/**
	 * @description Schedules a background job that sends again the selected issues it can retry, at once. A job that does
	 * not run all its items passes the rest to a new job. Of the issues the ids name, only those still open count as
	 * selected. These are grouped by the request each was logged for. The other open issues of the same requests are read
	 * too, whoever owns them, even though the operator did not select them.
	 *
	 * A request is skipped as a whole when the checks made before every run refuse any of its open issues, selected or
	 * not (see RunAgainCheck.findRefusal: Retry Issues off, the service paused or switched off, the call failed
	 * permanently, or an inbound issue with no request, or whose call has no hash of a keyed body or a cut address). It
	 * is also skipped when any of them is marked as possibly processed by the remote system (ExternalSystemMayHaveActed__c).
	 *
	 * A skipped request is not handed to the job, its issues stay open and none of them counts as queued. An issue that
	 * was not selected is never handed to the job and never counted: it can only hold its request back.
	 *
	 * The check of an inbound issue reads its call without the body (RequestRead.WITHOUT_BODY), and the other open issues
	 * of the requests are read with only the fields the checks need, so a large selection does not fill the memory the
	 * action may use. The queued count leaves out the issues the job would certainly skip, except an inbound issue whose
	 * call no longer holds the body or the parameters as they came in: the job reads each request whole just before it
	 * runs it, finds that, and skips the issue. The job may also skip a few for a call still in progress or a change made
	 * in between.
	 *
	 * Refuses, with a warn in the log and no job, a user without the Retry API Issue custom permission.
	 *
	 * @param issueIds The ids of the selected issues
	 *
	 * @return The id of the first job (null when no issue was handed over), how many issues were queued and how many were selected
	 */
	public static DTO_ScheduledBulkRetry scheduleBulkRetryOfIssues(Set<Id> issueIds)
	{
		DTO_ScheduledBulkRetry scheduledRetry = new DTO_ScheduledBulkRetry();
		scheduledRetry.queuedCount = 0;
		scheduledRetry.selectedCount = 0;

		if(!hasRetryPermission())
		{
			warnBulkRetryRefused('scheduleBulkRetryOfIssues');
			return scheduledRetry;
		}

		List<ApiIssue__c> openIssues = new List<ApiIssue__c>();
		for(ApiIssue__c issue : new SEL_ApiIssue().findByIdForRunAgain(issueIds))
		{
			if(issue.Status__c == SEL_ApiIssue.STATUS_OPEN)
			{
				openIssues.add(issue);
			}
		}
		scheduledRetry.selectedCount = openIssues.size();

		List<ApiIssue__c> unselectedIssues = findUnselectedOpenIssuesOfRequests(openIssues);
		List<ApiIssue__c> issuesToCheck = new List<ApiIssue__c>(openIssues);
		issuesToCheck.addAll(unselectedIssues);
		RunAgainCheck check = new RunAgainCheck(issuesToCheck, RequestRead.WITHOUT_BODY);
		List<List<ApiIssue__c>> requestGroups = selectRequestsToRetry(openIssues, unselectedIssues, check);
		for(List<ApiIssue__c> requestIssues : requestGroups)
		{
			scheduledRetry.queuedCount += requestIssues.size();
		}
		scheduledRetry.jobId = launchFailureReplay(requestGroups, 0);
		return scheduledRetry;
	}

	/**
	 * @description Logs, at warn, that a bulk retry was refused because the running user does not hold the Retry API Issue
	 * custom permission.
	 *
	 * @param entryName The name of the entry that refused, logged as the location
	 */
	private static void warnBulkRetryRefused(String entryName)
	{
		LOG_Builder.build()
				.warn('Bulk retry refused: ' + MISSING_PERMISSION_REASON)
				.emitAt(CTRL_RetryApiIssue.class.getName() + '/' + entryName);
	}

	/**
	 * @description Checks whether the remote system may already have processed a request: any of the issues logged for it
	 * is marked so (ExternalSystemMayHaveActed__c). A bulk retry never sends such a request again, from any of its issues:
	 * a success would resolve the marked issue too and hide the warning. The Retry button remains the operator's
	 * deliberate re-send.
	 *
	 * @param requestIssues The issues logged for one request
	 *
	 * @return True when any of them is marked as possibly processed
	 */
	private static Boolean hasAFlaggedIssue(List<ApiIssue__c> requestIssues)
	{
		for(ApiIssue__c issue : requestIssues)
		{
			if(issue.ExternalSystemMayHaveActed__c == true)
			{
				return true;
			}
		}
		return false;
	}

	/**
	 * @description Groups the issues by the request each was logged for, and keeps a request only when the checks accept
	 * every one of its open issues and none of them is marked as possibly processed by the remote system
	 * (ExternalSystemMayHaveActed__c).
	 *
	 * A request is kept or skipped as a whole: if one of its open issues is refused, for example because its call failed
	 * permanently, no other issue of that request may send it. The job applies the same rule to the issues it was handed when it runs.
	 *
	 * The open issues of a request that were not selected are checked too, but they are never handed to the job.
	 *
	 * Log saving is held while the requests are checked, so the warnings of many refused issues are published together.
	 *
	 * @param issues The issues to group: the issues a kept request hands to the job
	 * @param unselectedIssues Other open issues of the same requests, checked but never handed to the job
	 * @param check The checks made before every run, built for both lists
	 *
	 * @return The requests a bulk retry may send, one group of issues each
	 */
	private static List<List<ApiIssue__c>> selectRequestsToRetry(List<ApiIssue__c> issues, List<ApiIssue__c> unselectedIssues, RunAgainCheck check)
	{
		Map<String, List<ApiIssue__c>> issuesByRequestKey = groupByRequestKey(issues);
		Map<String, List<ApiIssue__c>> unselectedIssuesByRequestKey = groupByRequestKey(unselectedIssues);
		List<List<ApiIssue__c>> requestGroups = new List<List<ApiIssue__c>>();
		LOG_Builder.suspendSaving();
		try
		{
			for(String requestKey : issuesByRequestKey.keySet())
			{
				List<ApiIssue__c> requestIssues = issuesByRequestKey.get(requestKey);
				List<ApiIssue__c> issuesToCheck = new List<ApiIssue__c>(requestIssues);
				if(unselectedIssuesByRequestKey.containsKey(requestKey))
				{
					issuesToCheck.addAll(unselectedIssuesByRequestKey.get(requestKey));
				}
				if(!hasAFlaggedIssue(issuesToCheck) && check.selectAccepted(issuesToCheck).size() == issuesToCheck.size())
				{
					requestGroups.add(requestIssues);
				}
			}
		}
		finally
		{
			LOG_Builder.resumeSaving();
		}
		return requestGroups;
	}

	/**
	 * @description Groups the issues by the request each was logged for (see buildRequestKey), keeping their order.
	 *
	 * @param issues The issues to group
	 *
	 * @return The issues of each request, by request key
	 */
	private static Map<String, List<ApiIssue__c>> groupByRequestKey(List<ApiIssue__c> issues)
	{
		Map<String, List<ApiIssue__c>> issuesByRequestKey = new Map<String, List<ApiIssue__c>>();
		for(ApiIssue__c issue : issues)
		{
			String requestKey = buildRequestKey(issue);
			if(!issuesByRequestKey.containsKey(requestKey))
			{
				issuesByRequestKey.put(requestKey, new List<ApiIssue__c>());
			}
			issuesByRequestKey.get(requestKey).add(issue);
		}
		return issuesByRequestKey;
	}

	/**
	 * @description Finds the other open issues of the given issues' requests, whoever owns them
	 * (SEL_ApiIssue.findOpenOutboundByRequestParametersHashes): the ones the operator did not select, or the running user
	 * cannot see. Only an outbound issue with a request parameters hash shares its request with other issues (see
	 * buildRequestKey), so only those are looked up, and nothing is read when there is none.
	 *
	 * The read is limited to the given records. A request with no triggering record is found too, as a blank value in the
	 * list matches an issue with no record. Only the issues whose request key matches are kept.
	 *
	 * @param selectedIssues The issues already in hand: the selected open issues, or the unresolved issues of a service
	 *
	 * @return The other open issues of the same requests, not one of them in the given list
	 */
	private static List<ApiIssue__c> findUnselectedOpenIssuesOfRequests(List<ApiIssue__c> selectedIssues)
	{
		Set<String> serviceNames = new Set<String>();
		Set<String> requestParametersHashes = new Set<String>();
		Set<String> triggeringRecordValues = new Set<String>();
		for(ApiIssue__c issue : selectedIssues)
		{
			if(issue.Direction__c != SEL_ApiCall.TYPE_INBOUND && String.isNotBlank(issue.RequestParametersHash__c))
			{
				serviceNames.add(issue.ServiceName__c);
				requestParametersHashes.add(issue.RequestParametersHash__c);
				triggeringRecordValues.add(issue.TriggeringRecordId__c);
			}
		}
		List<ApiIssue__c> unselectedIssues = new List<ApiIssue__c>();
		if(requestParametersHashes.isEmpty())
		{
			return unselectedIssues;
		}
		Map<String, List<ApiIssue__c>> selectedIssuesByRequestKey = groupByRequestKey(selectedIssues);
		Set<Id> selectedIssueIds = UTIL_SObject.extractIds(selectedIssues);
		for(ApiIssue__c issue : new SEL_ApiIssue().findOpenOutboundByRequestParametersHashes(serviceNames, requestParametersHashes, triggeringRecordValues))
		{
			if(!selectedIssueIds.contains(issue.Id) && selectedIssuesByRequestKey.containsKey(buildRequestKey(issue)))
			{
				unselectedIssues.add(issue);
			}
		}
		return unselectedIssues;
	}

	/**
	 * @description Checks whether a service's setting lets the Retry action, Retry Selected or the bulk retry job run its
	 * requests again: the switch that disables every API is off, the switch for the request's direction (every inbound
	 * API or every outbound API) is off, the setting is active, its required feature flag is absent or on, and its bypass
	 * feature flag is absent or off. These mirror API_Base.performValidation, API_Inbound.isDisabled and
	 * API_Outbound.isDisabled, so a request they would abort is never run only to log a new open issue; a condition added
	 * there that decides whether a service may be called is added here in the same change.
	 *
	 * A service class cannot override isDisabled(): API_Outbound and API_Inbound override it without virtual. The
	 * validation errors a service class adds in getValidationErrors() are not mirrored: they belong to a handler
	 * instance, which this check does not build, and the run's own validation still refuses the request. Retry Issues is
	 * checked before this, by RunAgainCheck.findRefusal.
	 *
	 * @param setting The service's setting
	 * @param direction The direction of the issue's call: Inbound or Outbound
	 *
	 * @return True when the service accepts requests run again
	 */
	private static Boolean isServiceAcceptingRetries(ApiSetting__mdt setting, String direction)
	{
		String directionSwitch = direction == SEL_ApiCall.TYPE_INBOUND ? API_Inbound.FLAG_DISABLE_ALL_INBOUND_APIS : API_Outbound.FLAG_DISABLE_ALL_OUTBOUND_APIS;
		return !UTIL_FeatureFlag.isEnabled(API_Base.FLAG_DISABLE_ALL_APIS)
				&& !UTIL_FeatureFlag.isEnabled(directionSwitch)
				&& setting.IsActive__c
				&& (setting.RequiredFeatureFlag__c == null || UTIL_FeatureFlag.isEnabled(setting.RequiredFeatureFlag__r?.DeveloperName))
				&& (setting.BypassFeatureFlag__c == null || !UTIL_FeatureFlag.isEnabled(setting.BypassFeatureFlag__r?.DeveloperName));
	}

	/**
	 * @description Finds a service's setting, reading it once per service into the map the caller holds.
	 *
	 * @param serviceName The service whose setting is wanted
	 * @param settingByService The settings already read, by service name; the setting read is added to it
	 *
	 * @return The service's setting, or null when it has none
	 */
	private static ApiSetting__mdt findSettingByService(String serviceName, Map<String, ApiSetting__mdt> settingByService)
	{
		if(!settingByService.containsKey(serviceName))
		{
			settingByService.put(serviceName, new SEL_ApiSetting().findByClassName(serviceName));
		}
		return settingByService.get(serviceName);
	}

	/**
	 * @description Hands the issues to a first background job that sends each request again. Later jobs take the items
	 * an earlier job passes on. Every way of scheduling a bulk
	 * retry goes through here, after checking the Retry API Issue custom permission. Each item the job holds is one
	 * request's group of issue ids, so a batch of the job counts requests and every duplicate of a request is sent, or
	 * skipped, together.
	 *
	 * Every outbound request comes before every inbound one, and each kind keeps its order.
	 *
	 * A job that sends calls hands its inbound requests back to run in a new job, and in a chain of jobs those go to the
	 * front of the requests still waiting. With the outbound requests first, only the one job where the two kinds meet
	 * hands inbound requests back.
	 *
	 * @param requestGroups The issues to send again, one group per request
	 * @param delayMinutes Minutes to wait before the job starts
	 *
	 * @return The id of the first job, or null when there is nothing to send
	 */
	private static Id launchFailureReplay(List<List<ApiIssue__c>> requestGroups, Integer delayMinutes)
	{
		if(requestGroups.isEmpty())
		{
			return null;
		}

		List<Object> items = new List<Object>();
		List<Object> inboundItems = new List<Object>();
		for(List<ApiIssue__c> requestIssues : requestGroups)
		{
			List<Id> item = new List<Id>(UTIL_SObject.extractIds(requestIssues));
			if(requestIssues.get(0).Direction__c == SEL_ApiCall.TYPE_INBOUND)
			{
				inboundItems.add(item);
			}
			else
			{
				items.add(item);
			}
		}
		items.addAll(inboundItems);

		Integer jobSize = FLOW_CallApiAsync.resolveJobSize();

		UTIL_AsynchronousJobLauncher.DTO_AsynchronousJobRequest request =
				new UTIL_AsynchronousJobLauncher.DTO_AsynchronousJobRequest(items)
						.withDelayMinutes(delayMinutes)
						.withBatchSize(jobSize)
						.withQueueableJobSize(jobSize);

		return UTIL_AsynchronousJobLauncher.process(request, new FailureReplayProcessor());
	}

	/**
	 * @description Builds the key that names one request: the service, the record, the parameters hash and the idempotency
	 * key. An outbound issue with no parameters hash, and every inbound issue, is its own request, keyed by its own id, so a
	 * missing hash never takes unrelated requests for one.
	 *
	 * @param issue The issue whose request is named
	 *
	 * @return The request key
	 */
	private static String buildRequestKey(ApiIssue__c issue)
	{
		if(issue.Direction__c == SEL_ApiCall.TYPE_INBOUND || String.isBlank(issue.RequestParametersHash__c))
		{
			return String.valueOf(issue.Id);
		}
		return issue.ServiceName__c + '|' + issue.TriggeringRecordId__c + '|' + issue.RequestParametersHash__c + '|' + issue.IdempotencyKey__c;
	}

	/**
	 * @description Inner class to define structure of response body
	 */
	public class DTO_Response extends DTO_JsonBase
	{
		/**
		 * @description Boolean flag to identify if call is successful or not
		 */
		@AuraEnabled
		public Boolean callSuccessful;
		/**
		 * @description The text the user reads when the retry is refused or fails: a Custom Label, or the error text of the call
		 * that failed. It is set only when callSuccessful is false.
		 */
		@AuraEnabled
		public String errorMessage;
	}

	/**
	 * @description What scheduling a bulk retry of selected issues answers: the job and how many of the selection it holds.
	 */
	public class DTO_ScheduledBulkRetry extends DTO_JsonBase
	{
		/**
		 * @description The id of the first background job, or null when no issue was handed to a job. Later jobs take the
		 * items an earlier job passes on and have their own ids.
		 */
		public Id jobId;
		/**
		 * @description How many selected issues were handed to the job: the issues of each request kept. A request is kept
		 * when every open issue of it passed the checks made before every run and none was marked as possibly processed by
		 * the remote system. The job checks them again when it runs and may still skip a few.
		 */
		public Integer queuedCount;
		/**
		 * @description How many of the selected ids named an issue that was open when the selection was read.
		 */
		public Integer selectedCount;
	}

	/**
	 * @description The background job of a bulk retry, run by UTIL_AsynchronousJobLauncher. Each item is one request's
	 * group of issue ids. The job tells the job engine which items it did not run (getItemsNotRun), and the engine runs
	 * them in a new job. After a job failed on an error nothing caught, it names the items that may run again
	 * (getItemsToRunAgain).
	 */
	public class FailureReplayProcessor implements IF_Async.Processable, IF_Async.Recoverable
	{
		/**
		 * @description Where this processor's warnings are logged.
		 */
		private final String logLocation = CTRL_RetryApiIssue.class.getName() + '/FailureReplayProcessor';

		/**
		 * @description The items the current job did not run, in the order it was given them. Each job starts with an
		 * empty list.
		 */
		private List<Object> itemsNotRun = new List<Object>();

		/**
		 * @description The warning that follows the count of issues the job skipped because the remote system may already
		 * have processed their request.
		 */
		private final String skippedWarning = ' API issue(s) skipped: the remote system may already have processed the request; '
				+ 'run them from the API Issue list if you choose to';

		/**
		 * @description The warning that follows the count of issues the job skipped because a call for the same request or
		 * record is still in progress.
		 */
		private final String openCallWarning = ' API issue(s) skipped: a call for the same request or record is still in progress; '
				+ 'run them again when it has finished';

		/**
		 * @description The warning that follows the count of issues the job did not run because the checks made before
		 * every run refused them.
		 */
		private final String refusedWarning = ' API issue(s) skipped: Retry Issues is off, the service is paused, the call failed permanently, '
				+ 'or the call no longer holds the request as it was received; open the issue and press Retry to see which';

		/**
		 * @description The warning that follows the count of issues the job left open because their call was answered with
		 * mock data instead of by the other system.
		 */
		private final String mockAnsweredWarning = ' API issue(s) not resolved: the call was answered with mock data, not by the other system; '
				+ 'run them again when mock answers are turned off';

		/**
		 * @description How many issues of the current run stayed open because their call was answered with mock data.
		 */
		private Integer mockAnsweredCount = 0;

		/**
		 * @description How many issues of the current run were no longer open when the job ran.
		 */
		private Integer noLongerOpenCount = 0;

		/**
		 * @description How many issues of the current run the checks made before every run refused.
		 */
		private Integer refusedCount = 0;

		/**
		 * @description How many issues of the current run the remote system may already have processed.
		 */
		private Integer skippedCount = 0;

		/**
		 * @description Sends again each request the batch holds, as one group of issues logged for that request. Each issue is
		 * read again when the job runs: one no longer open (resolved since the job was scheduled) is left out and counted at
		 * warn, and one whose request the remote system may already have processed (ExternalSystemMayHaveActed__c) is never
		 * re-sent by an unattended job, stays open and is counted at warn; the Retry button remains the operator's deliberate
		 * re-send. Each open issue is then checked again as the Retry action checks it (see RunAgainCheck.findRefusal),
		 * because the setting, the switches or the call may have changed since the job was scheduled: a request with an
		 * issue the checks refuse is not run, its issues stay open and are counted at warn. Outbound requests are sent
		 * together, so no call is refused for work an earlier one left unsaved, and calls past the callout budget are
		 * deferred by the dispatcher. Log saving is held while the requests are checked, so the warnings of many refused
		 * issues are published together.
		 *
		 * A job that sent outbound calls replays no inbound request: a replay saves data and can fail the job, and a failed
		 * job would undo the record of a call that already left the org. Its inbound requests are handed back to run in a
		 * new job (see getItemsNotRun).
		 *
		 * In a job that sent no call, the inbound requests are replayed one at a time, and the job may stop early (see
		 * replayInboundIssues).
		 *
		 * The job runs as the user who scheduled it: when that user no longer holds the Retry API Issue custom permission,
		 * nothing is sent, replayed or handed back, and the count of issues refused is logged at warn.
		 *
		 * @param items The groups of ApiIssue__c ids to process, one group per request
		 */
		public void execute(List<Object> items)
		{
			itemsNotRun = new List<Object>();
			Map<Id, Object> itemByIssueId = mapItemByIssueId(items);
			Set<Id> issueIds = itemByIssueId.keySet();

			if(!hasRetryPermission())
			{
				LOG_Builder.build()
						.warn(issueIds.size() + ' API issue(s) refused: ' + MISSING_PERMISSION_REASON)
						.emitAt(logLocation);
				return;
			}

			mockAnsweredCount = 0;
			noLongerOpenCount = 0;
			skippedCount = 0;
			refusedCount = 0;
			Map<Id, ApiIssue__c> currentIssueById = new Map<Id, ApiIssue__c>(new SEL_ApiIssue().findByIdForRunAgain(issueIds));
			List<List<ApiIssue__c>> eligibleGroups = new List<List<ApiIssue__c>>();
			List<ApiIssue__c> eligibleIssues = new List<ApiIssue__c>();
			for(Object item : items)
			{
				List<ApiIssue__c> requestIssues = readEligibleIssues((List<Id>)item, currentIssueById);
				if(!requestIssues.isEmpty())
				{
					eligibleGroups.add(requestIssues);
					eligibleIssues.addAll(requestIssues);
				}
			}

			RunAgainCheck check = new RunAgainCheck(eligibleIssues);
			List<List<ApiIssue__c>> outboundGroups = new List<List<ApiIssue__c>>();
			List<ApiIssue__c> inboundIssues = new List<ApiIssue__c>();
			LOG_Builder.suspendSaving();
			try
			{
				for(List<ApiIssue__c> requestIssues : eligibleGroups)
				{
					if(check.selectAccepted(requestIssues).size() < requestIssues.size())
					{
						refusedCount += requestIssues.size();
					}
					else if(requestIssues.get(0).Direction__c == SEL_ApiCall.TYPE_INBOUND)
					{
						inboundIssues.addAll(requestIssues);
					}
					else
					{
						outboundGroups.add(requestIssues);
					}
				}
			}
			finally
			{
				LOG_Builder.resumeSaving();
			}
			if(retryOutboundIssues(outboundGroups))
			{
				handBack(inboundIssues, SENT_CALLS_REASON, itemByIssueId);
			}
			else
			{
				replayInboundIssues(inboundIssues, check, itemByIssueId);
			}
			logSkippedIssueCounts();
		}

		/**
		 * @description Gives the job engine the items the current job did not run, so that it runs them in a new job. They
		 * are the inbound requests of a job that sent outbound calls, or the inbound requests the job did not reach after it
		 * stopped early (see replayInboundIssues). The engine asks after the job ran, in the same transaction.
		 *
		 * @param items The items the job was given
		 *
		 * @return The items the job did not run, taken from items, or an empty list
		 */
		public List<Object> getItemsNotRun(List<Object> items)
		{
			return itemsNotRun;
		}

		/**
		 * @description Names the items of a failed job that may run again, each in a new job of its own. Everything the
		 * failed job saved was undone, so an inbound request can be replayed again.
		 *
		 * The issues are read again from the database, with the same rules the job uses (see readEligibleIssues). An item
		 * is named only when its request is inbound, its issue is still Open, and it is not marked as possibly processed by
		 * the remote system. An outbound request is never named, because its call may already have left the org.
		 *
		 * When any item is named, the count is logged at warn.
		 *
		 * @param items The items the failed job was given
		 *
		 * @return The items that may run again, taken from items in their order, or an empty list
		 */
		public List<Object> getItemsToRunAgain(List<Object> items)
		{
			Set<Id> issueIds = mapItemByIssueId(items).keySet();
			Map<Id, ApiIssue__c> currentIssueById = new Map<Id, ApiIssue__c>((List<ApiIssue__c>)new SEL_ApiIssue().findById(issueIds));
			List<Object> itemsToRunAgain = new List<Object>();
			Integer issueCount = 0;
			for(Object item : items)
			{
				List<ApiIssue__c> requestIssues = readEligibleIssues((List<Id>)item, currentIssueById);
				if(!requestIssues.isEmpty() && requestIssues.get(0).Direction__c == SEL_ApiCall.TYPE_INBOUND)
				{
					itemsToRunAgain.add(item);
					issueCount += requestIssues.size();
				}
			}
			if(!itemsToRunAgain.isEmpty())
			{
				LOG_Builder.build().warn(issueCount + RUN_AGAIN_MESSAGE).emitAt(logLocation);
			}
			return itemsToRunAgain;
		}

		/**
		 * @description Maps each issue id the items hold to the item that holds it. Each item is one request's group of
		 * issue ids.
		 *
		 * @param items The items the job was given
		 *
		 * @return The item that holds each issue id
		 */
		private Map<Id, Object> mapItemByIssueId(List<Object> items)
		{
			Map<Id, Object> itemByIssueId = new Map<Id, Object>();
			for(Object item : items)
			{
				for(Id issueId : (List<Id>)item)
				{
					itemByIssueId.put(issueId, item);
				}
			}
			return itemByIssueId;
		}

		/**
		 * @description Hands issues back to the job engine, which runs them in a new job, and logs at warn how many and why.
		 * Each issue's item is handed back in the order the issues are given; an inbound issue is alone in its item (see
		 * buildRequestKey). Nothing is logged when there is no issue.
		 *
		 * @param issues The issues the job did not run
		 * @param reason Why the job did not run them
		 * @param itemByIssueId The item the job was given for each issue id
		 */
		private void handBack(List<ApiIssue__c> issues, String reason, Map<Id, Object> itemByIssueId)
		{
			if(issues.isEmpty())
			{
				return;
			}
			for(ApiIssue__c issue : issues)
			{
				itemsNotRun.add(itemByIssueId.get(issue.Id));
			}
			LOG_Builder.build().warn(issues.size() + CONTINUE_IN_A_NEW_JOB + reason).emitAt(logLocation);
		}

		/**
		 * @description Logs at warn, one entry per reason, how many issues of the current run were not run or not resolved:
		 * the remote system may already have processed the request, the checks made before every run refused it, the issue
		 * was no longer open, or the call was answered with mock data. A reason with no issue logs nothing.
		 */
		private void logSkippedIssueCounts()
		{
			if(skippedCount > 0)
			{
				LOG_Builder.build().warn(skippedCount + skippedWarning).emitAt(logLocation);
			}
			if(refusedCount > 0)
			{
				LOG_Builder.build().warn(refusedCount + refusedWarning).emitAt(logLocation);
			}
			if(noLongerOpenCount > 0)
			{
				LOG_Builder.build().warn(noLongerOpenCount + ' API issue(s) skipped: the issue was no longer open when the job ran').emitAt(logLocation);
			}
			if(mockAnsweredCount > 0)
			{
				LOG_Builder.build().warn(mockAnsweredCount + mockAnsweredWarning).emitAt(logLocation);
			}
		}

		/**
		 * @description Reads one request's issues as they are now and keeps those still open. An issue deleted since the job
		 * was scheduled is left out, and one no longer open is counted for the warnings. When any open issue of the request
		 * is marked as possibly processed by the remote system, the request is not sent: none is kept, and all are counted
		 * for the warning.
		 *
		 * @param requestGroup The ids of the issues logged for one request
		 * @param currentIssueById The issues of the batch as they are now, by id
		 *
		 * @return The request's issues the job may send
		 */
		private List<ApiIssue__c> readEligibleIssues(List<Id> requestGroup, Map<Id, ApiIssue__c> currentIssueById)
		{
			List<ApiIssue__c> eligibleIssues = new List<ApiIssue__c>();
			for(Id issueId : requestGroup)
			{
				ApiIssue__c currentIssue = currentIssueById.get(issueId);
				if(currentIssue == null)
				{
					continue;
				}
				if(currentIssue.Status__c != SEL_ApiIssue.STATUS_OPEN)
				{
					noLongerOpenCount++;
				}
				else
				{
					eligibleIssues.add(currentIssue);
				}
			}
			if(hasAFlaggedIssue(eligibleIssues))
			{
				skippedCount += eligibleIssues.size();
				return new List<ApiIssue__c>();
			}
			return eligibleIssues;
		}

		/**
		 * @description Sends each outbound request again in one dispatch, one call per request from the first of its issues,
		 * then marks Resolved with the date (markIssuesResolved), in one update, every issue of each request whose call
		 * succeeded, whoever owns it. A call answered with mock data instead of by the other system does not count as a
		 * success: its issues stay open and are counted at warn. The job has checked the Retry API Issue custom permission
		 * and the checks made before every run before it gets here. Each new call links to the call of the request's first
		 * issue through PreviousAttempt__c. A request any of whose issues has its own call, or a call for its record, still
		 * in progress or waiting to be sent is not sent, its issues stay open and are counted at warn, so the job never
		 * sends a request that is already on its way.
		 *
		 * @param requestGroups The outbound issues to send again, one group per request
		 *
		 * @return True when the job sent at least one call, false when it sent none
		 */
		private Boolean retryOutboundIssues(List<List<ApiIssue__c>> requestGroups)
		{
			List<List<ApiIssue__c>> groupsToSend = selectRequestsToSend(requestGroups);
			if(groupsToSend.isEmpty())
			{
				return false;
			}
			List<ApiCall__c> retryCalls = new List<ApiCall__c>();
			for(List<ApiIssue__c> requestIssues : groupsToSend)
			{
				retryCalls.add(newRetryCall(requestIssues.get(0)));
			}
			List<API_Base> handlers = API_Dispatcher.execute(retryCalls);
			List<ApiIssue__c> resolvedIssues = new List<ApiIssue__c>();
			for(Integer index = 0; index < retryCalls.size(); index++)
			{
				API_Base handler = findHandlerOfCall(handlers, retryCalls.get(index));
				if(handler?.result?.isSuccess != true)
				{
					continue;
				}
				if(handler.result.isMocked == true)
				{
					mockAnsweredCount += groupsToSend.get(index).size();
				}
				else
				{
					resolvedIssues.addAll(groupsToSend.get(index));
				}
			}
			if(!resolvedIssues.isEmpty())
			{
				markIssuesResolved(resolvedIssues);
			}
			return true;
		}

		/**
		 * @description Keeps the requests the job may send: none of their issues has a call still in progress. The issues
		 * of requests left out for an open call are counted at warn.
		 *
		 * @param requestGroups The outbound issues the job holds, one group per request
		 *
		 * @return The requests to send, one group of issues each, in the order the job holds them
		 */
		private List<List<ApiIssue__c>> selectRequestsToSend(List<List<ApiIssue__c>> requestGroups)
		{
			List<ApiIssue__c> issues = new List<ApiIssue__c>();
			for(List<ApiIssue__c> requestIssues : requestGroups)
			{
				issues.addAll(requestIssues);
			}
			Set<Id> issueIdsWithAnOpenCall = collectIssueIdsWithAnOpenCall(issues);
			List<List<ApiIssue__c>> groupsToSend = new List<List<ApiIssue__c>>();
			Integer openCallCount = 0;
			for(List<ApiIssue__c> requestIssues : requestGroups)
			{
				Set<Id> requestIssueIds = UTIL_SObject.extractIds(requestIssues);
				requestIssueIds.retainAll(issueIdsWithAnOpenCall);
				if(!requestIssueIds.isEmpty())
				{
					openCallCount += requestIssues.size();
				}
				else
				{
					groupsToSend.add(requestIssues);
				}
			}
			if(openCallCount > 0)
			{
				LOG_Builder.build().warn(openCallCount + openCallWarning).emitAt(logLocation);
			}
			return groupsToSend;
		}

		/**
		 * @description Finds the issues that have a call still in progress or waiting to be sent: their own call, or any
		 * call made for their record, whoever started it.
		 *
		 * The Triggering Record ID can hold text that is not a record id, such as an order number. Then an open call with the
		 * same text also holds the issue back. Upper and lower case must be the same.
		 *
		 * Some values of exactly 15 letters and digits are also accepted as a record id in its short form. Such a value is
		 * checked both ways: as a record id, and as the same 15 characters of text.
		 *
		 * Each read runs only when there is something to look up. Call ids and record ids are held in one set, as no two
		 * records share an id.
		 *
		 * @param issues The outbound issues the job is about to send
		 *
		 * @return The ids of the issues with an open call
		 */
		private Set<Id> collectIssueIdsWithAnOpenCall(List<ApiIssue__c> issues)
		{
			Set<Id> callIds = UTIL_SObject.extractIds(issues, ApiIssue__c.ApiCall__c, true);
			Set<Id> recordIds = new Set<Id>();
			for(ApiIssue__c issue : issues)
			{
				recordIds.add(UTIL_SObject.validateId(issue.TriggeringRecordId__c));
			}
			recordIds.remove(null);
			Set<Id> idsWithAnOpenCall = new Set<Id>();
			if(!callIds.isEmpty())
			{
				idsWithAnOpenCall.addAll(UTIL_SObject.extractIds(new SEL_ApiCall().findOpenById(callIds)));
			}
			if(!recordIds.isEmpty())
			{
				idsWithAnOpenCall.addAll(UTIL_SObject.extractIds(new SEL_ApiCall().findOpenByTriggeringRecordIds(recordIds), ApiCall__c.TriggeringRecordId__c));
			}
			Set<String> textValuesWithAnOpenCall = findTextValuesWithAnOpenCall(issues);
			Set<Id> issueIdsWithAnOpenCall = new Set<Id>();
			for(ApiIssue__c issue : issues)
			{
				if(idsWithAnOpenCall.contains(issue.ApiCall__c) || idsWithAnOpenCall.contains(UTIL_SObject.validateId(issue.TriggeringRecordId__c))
						|| textValuesWithAnOpenCall.contains(issue.TriggeringRecordId__c))
				{
					issueIdsWithAnOpenCall.add(issue.Id);
				}
			}
			return issueIdsWithAnOpenCall;
		}

		/**
		 * @description Finds which Triggering Record ID texts of the issues have an open call that holds the same text, with
		 * the same upper and lower case. It looks at the values that are not record ids, and at values of exactly 15 letters
		 * and digits, which may be record ids or text.
		 *
		 * It reads nothing when no issue has such a value.
		 *
		 * @param issues The outbound issues the job is about to send
		 *
		 * @return The texts that an open call holds
		 */
		private Set<String> findTextValuesWithAnOpenCall(List<ApiIssue__c> issues)
		{
			Set<String> textValues = new Set<String>();
			for(ApiIssue__c issue : issues)
			{
				String triggeringRecordValue = issue.TriggeringRecordId__c;
				if(String.isNotBlank(triggeringRecordValue)
						&& (UTIL_SObject.validateId(triggeringRecordValue) == null || triggeringRecordValue.length() == SEL_ApiCall.SHORT_RECORD_ID_LENGTH))
				{
					textValues.add(triggeringRecordValue);
				}
			}
			Set<String> textValuesWithAnOpenCall = new Set<String>();
			if(!textValues.isEmpty())
			{
				for(ApiCall__c openCall : new SEL_ApiCall().findOpenByTriggeringRecordValues(textValues))
				{
					textValuesWithAnOpenCall.add(openCall.TriggeringRecordId__c);
				}
			}
			return textValuesWithAnOpenCall;
		}

		/**
		 * @description Finds the handler that holds a call record. The dispatcher returns no handler for a call it deferred
		 * past the callout budget or could not match to a service, so a handler is found by the record it holds, never by
		 * its position.
		 *
		 * @param handlers The handlers the dispatch returned
		 * @param retryCall The call record sent
		 *
		 * @return The handler that holds the call record, or null when no handler holds it
		 */
		private API_Base findHandlerOfCall(List<API_Base> handlers, ApiCall__c retryCall)
		{
			for(API_Base handler : handlers)
			{
				if(handler.apiCall === retryCall)
				{
					return handler;
				}
			}
			return null;
		}

		/**
		 * @description Replays the inbound issues one at a time. Each request was read and checked when the batch started
		 * (see RunAgainCheck). A replay answered with mock data resolves nothing: the issue stays open and the replay is
		 * counted for the warning at the end of the run.
		 *
		 * The first replay always runs, so every job makes progress. Before each later replay the job may stop (see
		 * findReasonToStop). For each limit the check uses the largest amount that one replay of this job has used so far.
		 *
		 * When the job stops, it hands the issues it did not reach back to the job engine, which runs them in a new job, and
		 * logs at warn how many and why (see handBack).
		 *
		 * @param issues The inbound issues to replay, each accepted by the checks made before every run
		 * @param check The checks made for this batch, which hold each issue's request
		 * @param itemByIssueId The item the job was given for each issue id
		 */
		private void replayInboundIssues(List<ApiIssue__c> issues, RunAgainCheck check, Map<Id, Object> itemByIssueId)
		{
			Integer largestDmlStatements = 0;
			Integer largestQueries = 0;
			Integer largestCpuTime = 0;
			for(Integer index = 0; index < issues.size(); index++)
			{
				String reasonToStop = index > 0 ? findReasonToStop(largestDmlStatements, largestQueries, largestCpuTime) : null;
				if(reasonToStop != null)
				{
					List<ApiIssue__c> issuesNotReached = new List<ApiIssue__c>();
					for(Integer remainingIndex = index; remainingIndex < issues.size(); remainingIndex++)
					{
						issuesNotReached.add(issues.get(remainingIndex));
					}
					handBack(issuesNotReached, reasonToStop, itemByIssueId);
					break;
				}
				Integer dmlStatementsBefore = UTIL_Limits.dmlStatements().used();
				Integer queriesBefore = UTIL_Limits.soqlQueries().used();
				Integer cpuTimeBefore = UTIL_Limits.cpuTime().used();
				DTO_InvocationResult invocationResult = replayInboundRequest(issues.get(index), check.getStoredRequest(issues.get(index)));
				if(invocationResult.success && invocationResult.isMockedResponse == true)
				{
					mockAnsweredCount++;
				}
				largestDmlStatements = Math.max(largestDmlStatements, UTIL_Limits.dmlStatements().used() - dmlStatementsBefore);
				largestQueries = Math.max(largestQueries, UTIL_Limits.soqlQueries().used() - queriesBefore);
				largestCpuTime = Math.max(largestCpuTime, UTIL_Limits.cpuTime().used() - cpuTimeBefore);
			}
		}

		/**
		 * @description Decides whether the job must stop before its next replay, and why. It stops when it can make no more
		 * callouts.
		 *
		 * It also stops when the DML statements, the queries or the CPU time left are fewer than the largest amount one
		 * replay of this job used, plus what the job keeps back for its work after the last replay (DML_STATEMENT_RESERVE,
		 * QUERY_RESERVE and CPU_TIME_RESERVE_MILLISECONDS).
		 *
		 * @param largestDmlStatements The most DML statements one replay of this job used
		 * @param largestQueries The most queries one replay of this job used
		 * @param largestCpuTime The most CPU time, in milliseconds, one replay of this job used
		 *
		 * @return The reason to stop, for the log entry, or null when the next replay may run
		 */
		private String findReasonToStop(Integer largestDmlStatements, Integer largestQueries, Integer largestCpuTime)
		{
			if(API_Dispatcher.isCalloutBudgetExhausted())
			{
				return CALLOUTS_REASON;
			}
			if(UTIL_Limits.dmlStatements().remaining() < largestDmlStatements + DML_STATEMENT_RESERVE)
			{
				return DML_STATEMENTS_REASON;
			}
			if(UTIL_Limits.soqlQueries().remaining() < largestQueries + QUERY_RESERVE)
			{
				return QUERIES_REASON;
			}
			if(UTIL_Limits.cpuTime().remaining() < largestCpuTime + CPU_TIME_RESERVE_MILLISECONDS)
			{
				return CPU_TIME_REASON;
			}
			return null;
		}
	}

	/**
	 * @description How much of each inbound issue's request a RunAgainCheck reads.
	 */
	private enum RequestRead
	{
		/**
		 * @description The whole request, body and files included, so every check can be made. The Retry action, the
		 * resolve action and the bulk retry job read this much.
		 */
		WHOLE_REQUEST,
		/**
		 * @description The call without its body and its parameters, so many issues can be checked at once without
		 * filling the memory a request may use. Retry Selected and the bulk retry read this much when they schedule the job.
		 */
		WITHOUT_BODY
	}

	/**
	 * @description The checks made before an issue's request is run again, by the Retry action, the resolve action,
	 * Retry Selected, the bulk retry and, for every issue again, the bulk retry job. It reads, once for all the issues it
	 * is given, each service's setting, each issue's call (for an outbound issue only whether the call failed permanently)
	 * and, for inbound issues, each request as it would be run again (API_InboundInvoker.readStoredRequests). When Retry
	 * Selected and the bulk retry schedule the job, it reads an inbound issue's call without the body instead
	 * (RequestRead.WITHOUT_BODY), and the job makes the checks that need the body.
	 */
	private inherited sharing class RunAgainCheck
	{
		/**
		 * @description Whether each inbound issue's whole request was read. When false, only the call without its body
		 * was read, and the checks that need the body are left to the bulk retry job.
		 */
		private final Boolean isRequestReadWhole;

		/**
		 * @description The settings already read, by service name.
		 */
		private final Map<String, ApiSetting__mdt> settingByService = new Map<String, ApiSetting__mdt>();

		/**
		 * @description The issues' calls, by call id: an inbound issue's call with its request fields, an outbound issue's
		 * call with only its permanent failure field.
		 */
		private final Map<Id, ApiCall__c> callById = new Map<Id, ApiCall__c>();

		/**
		 * @description The request each inbound issue would run again, by issue id. An issue with no request is left out.
		 */
		private final Map<Id, API_InboundInvoker.InboundRequest> storedRequestByIssueId = new Map<Id, API_InboundInvoker.InboundRequest>();

		/**
		 * @description Reads what the checks need for the given issues, with each inbound issue's whole request (see
		 * RequestRead.WHOLE_REQUEST).
		 *
		 * @param issues The issues that may be run again
		 */
		private RunAgainCheck(List<ApiIssue__c> issues)
		{
			this(issues, RequestRead.WHOLE_REQUEST);
		}

		/**
		 * @description Reads what the checks need for the given issues. The calls of inbound issues are read with their
		 * request fields (SEL_ApiCall.findRequestById), and each inbound issue's request is built from its call; or, for
		 * RequestRead.WITHOUT_BODY, they are read without the body and the parameters
		 * (SEL_ApiCall.findRequestWithoutBodyById), and no request is built. The calls of outbound issues are read with only
		 * their permanent failure field (SEL_ApiCall.findPermanentFailureById): the bulk retry job keeps this check while it
		 * sends, and an outbound call's request and response could fill the memory a run may use. A read runs only when
		 * there is something to read.
		 *
		 * The outbound issues that say Encrypted get their encrypted parameters with one query for the whole list
		 * (SVC_EncryptedValue.loadEncryptedFields), so the check of each one and the call built from it (newRetryCall) do
		 * not read them again one issue at a time.
		 *
		 * @param issues The issues that may be run again
		 * @param amountToRead How much of each inbound issue's request to read
		 */
		private RunAgainCheck(List<ApiIssue__c> issues, RequestRead amountToRead)
		{
			isRequestReadWhole = amountToRead == RequestRead.WHOLE_REQUEST;
			List<ApiIssue__c> inboundIssues = new List<ApiIssue__c>();
			List<ApiIssue__c> outboundIssues = new List<ApiIssue__c>();
			for(ApiIssue__c issue : issues)
			{
				if(issue.Direction__c == SEL_ApiCall.TYPE_INBOUND)
				{
					inboundIssues.add(issue);
				}
				else
				{
					outboundIssues.add(issue);
				}
			}
			readOutboundCalls(outboundIssues);
			SVC_EncryptedValue.loadEncryptedFields(outboundIssues);
			if(isRequestReadWhole)
			{
				readInboundRequests(inboundIssues);
			}
			else
			{
				readInboundCallsWithoutBody(inboundIssues);
			}
		}

		/**
		 * @description Reads the calls of outbound issues with only their permanent failure field
		 * (SEL_ApiCall.findPermanentFailureById). Nothing is read when no issue has a call.
		 *
		 * @param outboundIssues The outbound issues that may be run again
		 */
		private void readOutboundCalls(List<ApiIssue__c> outboundIssues)
		{
			Set<Id> outboundCallIds = UTIL_SObject.extractIds(outboundIssues, ApiIssue__c.ApiCall__c, true);
			if(!outboundCallIds.isEmpty())
			{
				callById.putAll(new SEL_ApiCall().findPermanentFailureById(outboundCallIds));
			}
		}

		/**
		 * @description Reads the calls of inbound issues with their request fields (SEL_ApiCall.findRequestById), then builds
		 * each inbound issue's request from its call. Nothing is read when there is nothing to read.
		 *
		 * @param inboundIssues The inbound issues that may be run again
		 */
		private void readInboundRequests(List<ApiIssue__c> inboundIssues)
		{
			Set<Id> inboundCallIds = UTIL_SObject.extractIds(inboundIssues, ApiIssue__c.ApiCall__c, true);
			if(!inboundCallIds.isEmpty())
			{
				callById.putAll(new SEL_ApiCall().findRequestById(inboundCallIds));
			}
			if(!inboundIssues.isEmpty())
			{
				storedRequestByIssueId.putAll(API_InboundInvoker.readStoredRequests(inboundIssues, callById));
			}
		}

		/**
		 * @description Reads the calls of inbound issues without their body and their parameters
		 * (SEL_ApiCall.findRequestWithoutBodyById). Nothing is read when no issue has a call.
		 *
		 * @param inboundIssues The inbound issues that may be run again
		 */
		private void readInboundCallsWithoutBody(List<ApiIssue__c> inboundIssues)
		{
			Set<Id> inboundCallIds = UTIL_SObject.extractIds(inboundIssues, ApiIssue__c.ApiCall__c, true);
			if(!inboundCallIds.isEmpty())
			{
				callById.putAll(new SEL_ApiCall().findRequestWithoutBodyById(inboundCallIds));
			}
		}

		/**
		 * @description Finds why an issue's request must not be run again. The checks, in this order, each with its own
		 * labelled message:
		 *
		 * 1. The service has no API setting, or Retry Issues is off in it.
		 * 2. The service does not accept requests now (see isServiceAcceptingRetries): it is inactive, a feature flag holds
		 *    it back, or every API, or every API of the issue's direction, is switched off.
		 * 3. The issue's call failed permanently (IsPermanentFailure__c): running it again cannot help.
		 * 4. For an inbound issue only: the issue has no request to run, a masking rule hid a value in the issue or in its
		 *    call, or its call no longer holds an exact copy of the request that came in (see
		 *    API_InboundInvoker.findRequestRefusal). When only the call without its body was read, only what is known
		 *    without the body is checked (see API_InboundInvoker.findRefusalWithoutTheBody).
		 * 5. For an outbound issue only: a masking rule hid a value in the issue's saved parameters, and the real value
		 *    was not kept or can no longer be used (see findOutboundRequestRefusal).
		 *
		 * An inbound issue gets the messages that speak of a request received; an outbound issue gets those that speak of a
		 * call sent.
		 *
		 * @param issue The issue, one of those the check was built for
		 *
		 * @return The message that says why, or null when the request may be run again
		 */
		private String findRefusal(ApiIssue__c issue)
		{
			Boolean isInbound = issue.Direction__c == SEL_ApiCall.TYPE_INBOUND;
			ApiSetting__mdt setting = findSettingByService(issue.ServiceName__c, settingByService);
			if(setting?.RetryIssues__c != true)
			{
				return isInbound ? System.Label.RetryApiIssue_ReplayNotEnabled : System.Label.RetryApiIssue_RetryNotEnabled;
			}
			if(!isServiceAcceptingRetries(setting, issue.Direction__c))
			{
				return isInbound ? System.Label.RetryApiIssue_ReplayServiceNotAccepting : System.Label.RetryApiIssue_ServiceNotAcceptingRetries;
			}
			if(callById.get(issue.ApiCall__c)?.IsPermanentFailure__c == true)
			{
				return System.Label.RetryApiIssue_PermanentFailure;
			}
			return isInbound ? findInboundRequestRefusal(issue) : findOutboundRequestRefusal(issue);
		}

		/**
		 * @description Finds why an outbound issue's request must not be sent again, from the issue's Reusable Data
		 * Protection field, which says whether a masking rule hid a value in the issue's saved parameters:
		 * - blank: nothing was hidden, and the request may be sent;
		 * - Encrypted: the real parameters were kept encrypted on the issue. The check reads them through
		 *   UTIL_FrameworkMasker.readWorkingFieldValue and keeps none of the text. When they can no longer be used (the
		 *   days they can be used for have passed, they do not belong to this issue, the key is missing, or masking is
		 *   off), the answer says the value can no longer be used, and the user is told to send the work again from its
		 *   source. No call is made;
		 * - Masked, or any other value: the real value was not kept, and the answer says so.
		 *
		 * The issue must be read with that field, and with its parameters, its service name and its triggering record
		 * (SEL_ApiIssue.findByIdForRunAgain and the other finders the controller uses). The encrypted parameters are put on
		 * the issues once for the whole list when the check is built.
		 *
		 * @param issue The outbound issue, one of those the check was built for
		 *
		 * @return The Custom Label RetryApiIssue_HiddenValueNotRetried filled with the reason, or null when the request may
		 * be sent
		 */
		private String findOutboundRequestRefusal(ApiIssue__c issue)
		{
			if(String.isBlank(issue.ReusableDataProtection__c))
			{
				return null;
			}
			try
			{
				UTIL_FrameworkMasker.readWorkingFieldValue(issue, ApiIssue__c.RequestParameters__c);
				return null;
			}
			catch(UTIL_Exceptions.HiddenValueException refusal)
			{
				String reason = refusal.reason == UTIL_Exceptions.HiddenValueReason.NO_LONGER_USABLE
						? System.Label.HiddenValue_NoLongerUsableReason
						: System.Label.HiddenValue_Reason;
				return String.format(System.Label.RetryApiIssue_HiddenValueNotRetried, new List<Object> {reason});
			}
		}

		/**
		 * @description Finds why an inbound issue's request must not be run again, from the request when it was read
		 * whole (API_InboundInvoker.findRequestRefusal), or else from the call read without its body
		 * (API_InboundInvoker.findRefusalWithoutTheBody).
		 *
		 * @param issue The inbound issue, one of those the check was built for
		 *
		 * @return The message that says why, or null when nothing found stops the request from running
		 */
		private String findInboundRequestRefusal(ApiIssue__c issue)
		{
			return isRequestReadWhole
					? API_InboundInvoker.findRequestRefusal(getStoredRequest(issue))
					: API_InboundInvoker.findRefusalWithoutTheBody(issue, callById.get(issue.ApiCall__c));
		}

		/**
		 * @description Keeps the issues the checks accept (see findRefusal).
		 *
		 * @param issues The issues to check, each one of those the check was built for
		 *
		 * @return The issues that may be run again, in the order given
		 */
		private List<ApiIssue__c> selectAccepted(List<ApiIssue__c> issues)
		{
			List<ApiIssue__c> acceptedIssues = new List<ApiIssue__c>();
			for(ApiIssue__c issue : issues)
			{
				if(findRefusal(issue) == null)
				{
					acceptedIssues.add(issue);
				}
			}
			return acceptedIssues;
		}

		/**
		 * @description Returns the request an inbound issue would run again.
		 *
		 * @param issue The inbound issue
		 *
		 * @return The request, or null when the issue has none
		 */
		private API_InboundInvoker.InboundRequest getStoredRequest(ApiIssue__c issue)
		{
			return storedRequestByIssueId.get(issue.Id);
		}
	}
}