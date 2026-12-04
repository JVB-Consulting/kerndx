/**
 * Section 54f: Inbound API switched off (step 2 of 3): a repeat of a completed request is refused
 *
 * Runs after section 54e and after the fixture that switches every inbound API off:
 *   node release-testing/runner/cmdt-deployer.js section54-inbound-apis-disabled
 * Then deploy section54-inbound-apis-enabled and run section 54g. The header of section 54e explains the three steps.
 *
 * Sends again the request that completed in section 54e, with the same Idempotency-Key and the same body. While the
 * inbound APIs are switched off, the framework answers nothing from the completed call:
 *   54f-1: the caller gets HTTP 400 with the switch's error text, "API has been disabled", and not the stored answer.
 *   54f-2: the refused call is saved as Aborted with the key, and marked as a repeat (Is Idempotency Hit), so the read
 *          of the key that finds the completed call keeps leaving it out. It writes no issue. The completed call of
 *          54e is unchanged.
 *
 * The echo service ships with Log Issues off, so the "no issue" check here holds for that reason too; the
 * framework's unit tests prove that a refused repeat writes no issue for a service that logs issues.
 *
 * Prerequisites:
 *   - section 54e passed for the running user
 *   - the DisableAllInboundAPIs feature flag on (fixture section54-inbound-apis-disabled)
 *
 * Run:
 *   sf apex run --file release-testing/scripts/section-54f-switched-off-inbound-refused.apex -o $SF_SUBSCRIBER_ORG_ALIAS
 */

System.debug(LoggingLevel.INFO, '');
System.debug(LoggingLevel.INFO, '=== Section 54f: Inbound API switched off, step 2: the repeat is refused ===');

kern.TRG_Base.clearAllBypasses();
kern.UTIL_ValidationRule.clearAllBypasses();

Integer pass = 0;
Integer fail = 0;
List<String> failures = new List<String>();

final String ECHO_URI = '/services/apexrest/echo';
final String CONTENT_TYPE_HEADER = 'Content-Type';
final String IDEMPOTENCY_KEY_HEADER = 'Idempotency-Key';
final String KEY_PATTERN = 'section54-switched-off-%';
final String PROBE_BODY = '{"message":"section 54 switched-off probe"}';
final String PROBE_MESSAGE = 'section 54 switched-off probe';
final String ERROR_API_DISABLED = 'API has been disabled';
final String FLAG_DISABLE_ALL_INBOUND_APIS = 'DisableAllInboundAPIs';
final String STATUS_COMPLETED = 'Completed';
final String STATUS_ABORTED = 'Aborted';
final Id RUNNING_USER_ID = UserInfo.getUserId();

String idempotencyKey = null;
Id completedCallId = null;
Datetime startedAt = Datetime.now();

// Scenario 54f-1: the repeat gets HTTP 400 with the switch's error and no stored answer
try
{
	Assert.isTrue(kern.UTIL_FeatureFlag.isEnabled(FLAG_DISABLE_ALL_INBOUND_APIS),
			'54f-1: the DisableAllInboundAPIs flag must be on for this step; deploy section54-inbound-apis-disabled first');

	List<kern__ApiCall__c> completedCalls =
	[
			SELECT
					Id,
					kern__IdempotencyKey__c
			FROM kern__ApiCall__c
			WHERE kern__IdempotencyKey__c LIKE :KEY_PATTERN
			AND CreatedById = :RUNNING_USER_ID
			AND kern__Status__c = :STATUS_COMPLETED
			AND kern__IsIdempotencyHit__c = FALSE
			ORDER BY CreatedDate DESC
			LIMIT 1
	];
	Assert.areEqual(1, completedCalls.size(), '54f-1: the completed call of section 54e was not found; run section 54e first');
	idempotencyKey = completedCalls[0].kern__IdempotencyKey__c;
	completedCallId = completedCalls[0].Id;

	RestRequest repeatedRequest = new RestRequest();
	repeatedRequest.requestURI = ECHO_URI;
	repeatedRequest.httpMethod = 'POST';
	repeatedRequest.addHeader(CONTENT_TYPE_HEADER, 'application/json');
	repeatedRequest.addHeader(IDEMPOTENCY_KEY_HEADER, idempotencyKey);
	repeatedRequest.requestBody = Blob.valueOf(PROBE_BODY);
	RestContext.request = repeatedRequest;
	RestContext.response = new RestResponse();

	kern.REST_Echo.echo();

	Assert.areEqual(400, RestContext.response.statusCode, '54f-1: a switched-off API should refuse the repeat with HTTP 400');
	String answer = RestContext.response.responseBody == null ? '' : RestContext.response.responseBody.toString();
	Assert.isTrue(answer.contains(ERROR_API_DISABLED), '54f-1: the answer should hold the switch\'s error "' + ERROR_API_DISABLED + '"; it was: ' + answer);
	Assert.isFalse(answer.contains(PROBE_MESSAGE), '54f-1: the answer must not hold the stored answer of the completed call; it was: ' + answer);

	System.debug(LoggingLevel.INFO, '54f-1 PASS: the repeat got HTTP 400 with "' + ERROR_API_DISABLED + '" and not the stored answer');
	pass++;
}
catch(Exception scenarioError)
{
	System.debug(LoggingLevel.ERROR, '54f-1 FAIL: ' + scenarioError.getMessage() + '\n' + scenarioError.getStackTraceString());
	failures.add('54f-1: ' + scenarioError.getMessage());
	fail++;
}

// Scenario 54f-2: the refused call is Aborted, keeps the key, is marked as a repeat and writes no issue
try
{
	Assert.isNotNull(idempotencyKey, '54f-2: no key to check, because 54f-1 did not find the completed call');

	List<kern__ApiCall__c> refusedCalls =
	[
			SELECT
					Id,
					kern__Status__c,
					kern__IdempotencyKey__c,
					kern__IsIdempotencyHit__c
			FROM kern__ApiCall__c
			WHERE kern__IdempotencyKey__c = :idempotencyKey
			AND CreatedById = :RUNNING_USER_ID
			AND CreatedDate >= :startedAt
			AND Id != :completedCallId
	];
	Assert.areEqual(1, refusedCalls.size(), '54f-2: exactly one call should be saved for the refused repeat');
	Assert.areEqual(STATUS_ABORTED, refusedCalls[0].kern__Status__c, '54f-2: the refused call should be Aborted');
	Assert.areEqual(idempotencyKey, refusedCalls[0].kern__IdempotencyKey__c, '54f-2: the refused call should keep the key');
	Assert.isTrue(refusedCalls[0].kern__IsIdempotencyHit__c, '54f-2: the refused call should be marked as a repeat of the completed call');

	Integer issueCount =
	[
			SELECT COUNT()
			FROM kern__ApiIssue__c
			WHERE kern__ApiCall__r.kern__IdempotencyKey__c = :idempotencyKey
	];
	Assert.areEqual(0, issueCount, '54f-2: a refused repeat of a completed call should write no issue');

	kern__ApiCall__c completedCall =
	[
			SELECT
					kern__Status__c,
					kern__IsIdempotencyHit__c
			FROM kern__ApiCall__c
			WHERE Id = :completedCallId
	];
	Assert.areEqual(STATUS_COMPLETED, completedCall.kern__Status__c, '54f-2: the completed call of section 54e should stay Completed');
	Assert.isFalse(completedCall.kern__IsIdempotencyHit__c, '54f-2: the completed call of section 54e should stay the first request of its key');

	System.debug(LoggingLevel.INFO, '54f-2 PASS: the refused call is Aborted, keeps the key, is marked as a repeat and wrote no issue');
	pass++;
}
catch(Exception scenarioError)
{
	System.debug(LoggingLevel.ERROR, '54f-2 FAIL: ' + scenarioError.getMessage() + '\n' + scenarioError.getStackTraceString());
	failures.add('54f-2: ' + scenarioError.getMessage());
	fail++;
}

// Summary
System.debug(LoggingLevel.INFO, '');
System.debug(LoggingLevel.INFO, 'Section 54f: ' + pass + ' passed, ' + fail + ' failed');
if(fail > 0)
{
	System.debug(LoggingLevel.ERROR, '=== Section 54f FAILED: deploy section54-inbound-apis-enabled before anything else runs on this org ===');
	for(String message : failures)
	{
		System.debug(LoggingLevel.ERROR, '  - ' + message);
	}
	throw new System.AssertException('Section 54f failed: ' + fail + ' scenarios');
}
else
{
	System.debug(LoggingLevel.INFO, '=== Section 54f COMPLETE: now deploy section54-inbound-apis-enabled and run section 54g ===');
}
