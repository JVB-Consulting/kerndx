/**
 * Section 54e: Inbound API switched off (step 1 of 3): a request with an Idempotency-Key completes
 *
 * Sections 54e, 54f and 54g prove on the installed package that an inbound API that is switched off answers
 * nothing, not even a stored answer. Idempotency means that a caller can send the same request again with the same
 * Idempotency-Key header and get the first answer back, without the request running a second time.
 *
 *   54e (this script): the switch is off, as shipped. A request with a new key completes and its call is saved.
 *   Then deploy the fixture that switches every inbound API off:
 *     node release-testing/runner/cmdt-deployer.js section54-inbound-apis-disabled
 *   54f: the same request again is refused with status 400 and the switch's error, and the stored answer is not sent.
 *   Then deploy the fixture that puts the switch back as shipped:
 *     node release-testing/runner/cmdt-deployer.js section54-inbound-apis-enabled
 *   54g: the same request again gets the stored answer; then the calls of the three steps are deleted.
 *
 * The three steps use the framework's own echo service (kern.REST_Echo, setting Echo), which ships active with
 * Idempotency Enabled ticked and answers with the body it was sent. Each step runs as the same user, because a key
 * belongs to the user who sent it.
 *
 * Run-isolation: deletes the calls (and their issues) that an earlier, unfinished run of these steps left for the
 * running user, then sends one request with a new key.
 *
 * Prerequisites:
 *   - subscriber scratch org with the kern managed package installed
 *   - the DisableAllInboundAPIs and DisableAllAPIs feature flags off (shipped)
 *   - Kern Administrator on the running user: without its Delete API Records permission the deletes of an earlier
 *     run's calls are refused
 *
 * Run:
 *   sf apex run --file release-testing/scripts/section-54e-switched-off-inbound-launch.apex -o $SF_SUBSCRIBER_ORG_ALIAS
 */

System.debug(LoggingLevel.INFO, '');
System.debug(LoggingLevel.INFO, '=== Section 54e: Inbound API switched off, step 1: a keyed request completes ===');

kern.TRG_Base.clearAllBypasses();
kern.UTIL_ValidationRule.clearAllBypasses();

Integer pass = 0;
Integer fail = 0;
List<String> failures = new List<String>();

final String ECHO_URI = '/services/apexrest/echo';
final String CONTENT_TYPE_HEADER = 'Content-Type';
final String IDEMPOTENCY_KEY_HEADER = 'Idempotency-Key';
final String KEY_PREFIX = 'section54-switched-off-';
final String KEY_PATTERN = KEY_PREFIX + '%';
final String PROBE_BODY = '{"message":"section 54 switched-off probe"}';
final String FLAG_DISABLE_ALL_INBOUND_APIS = 'DisableAllInboundAPIs';
final String FLAG_DISABLE_ALL_APIS = 'DisableAllAPIs';
final String STATUS_COMPLETED = 'Completed';
final Id RUNNING_USER_ID = UserInfo.getUserId();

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

// Scenario 54e: the inbound APIs are on, as shipped, and a request with a new key completes with the echoed body
try
{
	Assert.isFalse(kern.UTIL_FeatureFlag.isEnabled(FLAG_DISABLE_ALL_INBOUND_APIS),
			'54e: the DisableAllInboundAPIs flag must be off before this step; deploy section54-inbound-apis-enabled first');
	Assert.isFalse(kern.UTIL_FeatureFlag.isEnabled(FLAG_DISABLE_ALL_APIS), '54e: the DisableAllAPIs flag must be off before this step');

	String idempotencyKey = KEY_PREFIX + String.valueOf(Datetime.now().getTime());

	RestRequest keyedRequest = new RestRequest();
	keyedRequest.requestURI = ECHO_URI;
	keyedRequest.httpMethod = 'POST';
	keyedRequest.addHeader(CONTENT_TYPE_HEADER, 'application/json');
	keyedRequest.addHeader(IDEMPOTENCY_KEY_HEADER, idempotencyKey);
	keyedRequest.requestBody = Blob.valueOf(PROBE_BODY);
	RestContext.request = keyedRequest;
	RestContext.response = new RestResponse();

	kern.REST_Echo.echo();

	Assert.areEqual(200, RestContext.response.statusCode, '54e: the keyed request should complete with HTTP 200');
	String answer = RestContext.response.responseBody == null ? '' : RestContext.response.responseBody.toString();
	Assert.areEqual(PROBE_BODY, answer, '54e: the echo service should answer with the body it was sent');

	List<kern__ApiCall__c> keyedCalls =
	[
			SELECT
					Id,
					kern__Status__c,
					kern__IsIdempotencyHit__c,
					kern__Response__c
			FROM kern__ApiCall__c
			WHERE kern__IdempotencyKey__c = :idempotencyKey
			AND CreatedById = :RUNNING_USER_ID
	];
	Assert.areEqual(1, keyedCalls.size(), '54e: exactly one call should be saved for the key');
	Assert.areEqual(STATUS_COMPLETED, keyedCalls[0].kern__Status__c, '54e: the call should be Completed');
	Assert.isFalse(keyedCalls[0].kern__IsIdempotencyHit__c, '54e: the first request of a key is not a repeat');
	Assert.areEqual(PROBE_BODY, keyedCalls[0].kern__Response__c, '54e: the call should store the answer that a repeat gets back');

	System.debug(LoggingLevel.INFO, '54e PASS: the keyed request completed with HTTP 200 and its call stores the answer (key ' + idempotencyKey + ')');
	pass++;
}
catch(Exception scenarioError)
{
	System.debug(LoggingLevel.ERROR, '54e FAIL: ' + scenarioError.getMessage() + '\n' + scenarioError.getStackTraceString());
	failures.add('54e: ' + scenarioError.getMessage());
	fail++;
}

// Summary
System.debug(LoggingLevel.INFO, '');
System.debug(LoggingLevel.INFO, 'Section 54e: ' + pass + ' passed, ' + fail + ' failed');
if(fail > 0)
{
	System.debug(LoggingLevel.ERROR, '=== Section 54e FAILED ===');
	for(String message : failures)
	{
		System.debug(LoggingLevel.ERROR, '  - ' + message);
	}
	throw new System.AssertException('Section 54e failed: ' + fail + ' scenarios');
}
else
{
	System.debug(LoggingLevel.INFO, '=== Section 54e COMPLETE: now deploy section54-inbound-apis-disabled and run section 54f ===');
}
