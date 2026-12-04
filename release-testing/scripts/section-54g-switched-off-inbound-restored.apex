/**
 * Section 54g: Inbound API switched off (step 3 of 3): with the switch put back, the repeat gets the stored answer
 *
 * Runs after section 54f and after the fixture that puts the switch back as shipped:
 *   node release-testing/runner/cmdt-deployer.js section54-inbound-apis-enabled
 * The header of section 54e explains the three steps.
 *
 * Sends the request of section 54e a third time, with the same Idempotency-Key and the same body:
 *   54g-1: the switch is off again, as section 54e found it, and the caller gets HTTP 200 with the stored answer.
 *   54g-2: the request did not run again. The new call is marked as a repeat, and the only call of the key that is
 *          not a repeat is still the completed call of section 54e. The refusal of 54f did not push that call out of
 *          the read of the key.
 *   54g-3: the calls and issues of the three steps are deleted, proved by query.
 *
 * Prerequisites:
 *   - sections 54e and 54f passed for the running user
 *   - the DisableAllInboundAPIs feature flag off again (fixture section54-inbound-apis-enabled)
 *   - Kern Administrator on the running user: without its Delete API Records permission the cleanup of 54g-3 is refused
 *
 * Run:
 *   sf apex run --file release-testing/scripts/section-54g-switched-off-inbound-restored.apex -o $SF_SUBSCRIBER_ORG_ALIAS
 */

System.debug(LoggingLevel.INFO, '');
System.debug(LoggingLevel.INFO, '=== Section 54g: Inbound API switched off, step 3: the switch is back and the repeat gets the stored answer ===');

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
final String FLAG_DISABLE_ALL_INBOUND_APIS = 'DisableAllInboundAPIs';
final String STATUS_COMPLETED = 'Completed';
final String STATUS_ABORTED = 'Aborted';
final Id RUNNING_USER_ID = UserInfo.getUserId();

String idempotencyKey = null;
Id completedCallId = null;
Datetime startedAt = Datetime.now();

// Scenario 54g-1: the switch is off again and the repeat gets the stored answer with HTTP 200
try
{
	Assert.isFalse(kern.UTIL_FeatureFlag.isEnabled(FLAG_DISABLE_ALL_INBOUND_APIS),
			'54g-1: the DisableAllInboundAPIs flag must be off again for this step; deploy section54-inbound-apis-enabled first');

	List<kern__ApiCall__c> completedCalls =
	[
			SELECT
					Id,
					kern__IdempotencyKey__c,
					kern__Response__c
			FROM kern__ApiCall__c
			WHERE kern__IdempotencyKey__c LIKE :KEY_PATTERN
			AND CreatedById = :RUNNING_USER_ID
			AND kern__Status__c = :STATUS_COMPLETED
			AND kern__IsIdempotencyHit__c = FALSE
			ORDER BY CreatedDate DESC
			LIMIT 1
	];
	Assert.areEqual(1, completedCalls.size(), '54g-1: the completed call of section 54e was not found; run sections 54e and 54f first');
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

	Assert.areEqual(200, RestContext.response.statusCode, '54g-1: with the switch put back, the repeat should get HTTP 200');
	String answer = RestContext.response.responseBody == null ? '' : RestContext.response.responseBody.toString();
	Assert.areEqual(completedCalls[0].kern__Response__c, answer, '54g-1: the repeat should get the answer stored on the completed call');

	System.debug(LoggingLevel.INFO, '54g-1 PASS: the switch is off again and the repeat got HTTP 200 with the stored answer');
	pass++;
}
catch(Exception scenarioError)
{
	System.debug(LoggingLevel.ERROR, '54g-1 FAIL: ' + scenarioError.getMessage() + '\n' + scenarioError.getStackTraceString());
	failures.add('54g-1: ' + scenarioError.getMessage());
	fail++;
}

// Scenario 54g-2: the request did not run again; the completed call is still the only call of the key that is not a repeat
try
{
	Assert.isNotNull(idempotencyKey, '54g-2: no key to check, because 54g-1 did not find the completed call');

	List<kern__ApiCall__c> repeatCalls =
	[
			SELECT
					Id,
					kern__Status__c,
					kern__IsIdempotencyHit__c
			FROM kern__ApiCall__c
			WHERE kern__IdempotencyKey__c = :idempotencyKey
			AND CreatedById = :RUNNING_USER_ID
			AND CreatedDate >= :startedAt
			AND Id != :completedCallId
	];
	Assert.areEqual(1, repeatCalls.size(), '54g-2: exactly one call should be saved for this repeat');
	Assert.areEqual(STATUS_COMPLETED, repeatCalls[0].kern__Status__c, '54g-2: the repeat answered from the completed call should be Completed');
	Assert.isTrue(repeatCalls[0].kern__IsIdempotencyHit__c, '54g-2: the repeat should be marked as answered from the completed call');

	List<kern__ApiCall__c> firstRequestCalls =
	[
			SELECT Id
			FROM kern__ApiCall__c
			WHERE kern__IdempotencyKey__c = :idempotencyKey
			AND CreatedById = :RUNNING_USER_ID
			AND kern__IsIdempotencyHit__c = FALSE
	];
	Assert.areEqual(1, firstRequestCalls.size(), '54g-2: the request should have run once, so one call of the key is not a repeat');
	Assert.areEqual(completedCallId, firstRequestCalls[0].Id, '54g-2: that call should be the completed call of section 54e');

	Integer abortedRepeatCount =
	[
			SELECT COUNT()
			FROM kern__ApiCall__c
			WHERE kern__IdempotencyKey__c = :idempotencyKey
			AND CreatedById = :RUNNING_USER_ID
			AND kern__Status__c = :STATUS_ABORTED
			AND kern__IsIdempotencyHit__c = TRUE
	];
	Assert.areEqual(1, abortedRepeatCount, '54g-2: the refused repeat of section 54f should still be there, Aborted and marked as a repeat');

	System.debug(LoggingLevel.INFO, '54g-2 PASS: the request did not run again; the completed call is still the only call of the key that is not a repeat');
	pass++;
}
catch(Exception scenarioError)
{
	System.debug(LoggingLevel.ERROR, '54g-2 FAIL: ' + scenarioError.getMessage() + '\n' + scenarioError.getStackTraceString());
	failures.add('54g-2: ' + scenarioError.getMessage());
	fail++;
}

// Scenario 54g-3: cleanup of the three steps, proved by query
try
{
	delete
	[
			SELECT Id
			FROM kern__ApiIssue__c
			WHERE kern__ApiCall__r.kern__IdempotencyKey__c LIKE :KEY_PATTERN
			AND kern__ApiCall__r.CreatedById = :RUNNING_USER_ID
	];
	delete
	[
			SELECT Id
			FROM kern__ApiCall__c
			WHERE kern__IdempotencyKey__c LIKE :KEY_PATTERN
			AND CreatedById = :RUNNING_USER_ID
	];

	Integer leftCallCount =
	[
			SELECT COUNT()
			FROM kern__ApiCall__c
			WHERE kern__IdempotencyKey__c LIKE :KEY_PATTERN
			AND CreatedById = :RUNNING_USER_ID
	];
	Assert.areEqual(0, leftCallCount, '54g-3: no call of the three steps should be left');

	System.debug(LoggingLevel.INFO, '54g-3 PASS: the calls of sections 54e to 54g are deleted');
	pass++;
}
catch(Exception scenarioError)
{
	System.debug(LoggingLevel.ERROR, '54g-3 FAIL: ' + scenarioError.getMessage() + '\n' + scenarioError.getStackTraceString());
	failures.add('54g-3: ' + scenarioError.getMessage());
	fail++;
}

// Summary
System.debug(LoggingLevel.INFO, '');
System.debug(LoggingLevel.INFO, 'Section 54g: ' + pass + ' passed, ' + fail + ' failed');
if(fail > 0)
{
	System.debug(LoggingLevel.ERROR, '=== Section 54g FAILED ===');
	for(String message : failures)
	{
		System.debug(LoggingLevel.ERROR, '  - ' + message);
	}
	throw new System.AssertException('Section 54g failed: ' + fail + ' scenarios');
}
else
{
	System.debug(LoggingLevel.INFO, '=== Section 54g COMPLETE: the inbound switch is back as shipped ===');
}
