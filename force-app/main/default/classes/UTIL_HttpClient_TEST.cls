// SPDX-License-Identifier: Apache-2.0
/**
 * @description Unit tests for UTIL_HttpClient fluent HTTP client facade routed through API_Dispatcher.
 *
 * @see UTIL_HttpClient
 *
 * @author Jason van Beukering
 *
 * @group Web Services
 *
 * @date February 2026, December 2026
 */
@IsTest(seeAllData=false isParallel=false)
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs,PMD.ApexUnitTestClassShouldHaveAsserts,PMD.CyclomaticComplexity')
private class UTIL_HttpClient_TEST
{
	/**
	 * @description Test credential name.
	 */
	private static final String TEST_CREDENTIAL = 'TestCredential';

	/**
	 * @description Test URL path for callouts.
	 */
	private static final String TEST_PATH = '/api/v1/resource';

	/**
	 * @description The service name for DefaultOutboundHandler mock registration.
	 * DefaultOutboundHandler.getServiceName() returns the credential name.
	 */
	private static final String HANDLER_SERVICE = TEST_CREDENTIAL;

	/**
	 * @description Valid JSON response body for success mocks.
	 */
	private static final String RESPONSE_BODY = '{"status":"ok","id":"12345"}';

	/**
	 * @description A second credential, for calls that must not share the first credential's own circuit breaker.
	 */
	private static final String OTHER_CREDENTIAL = 'OtherTestCredential';

	/**
	 * @description The length of a random circuit breaker name, so no breaker state left by another test is shared.
	 */
	private static final Integer RANDOM_BREAKER_NAME_LENGTH = 16;

	/**
	 * @description The maximum number of retries of a client call that is saved at Retry by its first run.
	 */
	private static final Integer CLIENT_RETRY_BUDGET = 3;

	/**
	 * @description The wait, in seconds, before the scheduled retry of a call that is saved at Retry by its first run.
	 */
	private static final Integer RETRY_BACKOFF_SECONDS = 30;

	/**
	 * @description The status text of a mock answer that asks the caller to slow down (HTTP 429).
	 */
	private static final String TOO_MANY_REQUESTS_STATUS = 'Too Many Requests';

	/**
	 * @description The maximum number of retries in the service setting of the handler DelegateWithItsOwnSetting.
	 */
	private static final Integer DELEGATE_RETRY_BUDGET = 5;

	/**
	 * @description The name of the caller's own parameter on a call made through useHandler(...).
	 */
	private static final String DELEGATE_PARAMETER_NAME = 'orderNumber';

	/**
	 * @description How many calls were handed to the counting handler (CountingDelegate) in the running test.
	 */
	private static Integer delegateProcessCount = 0;

	/**
	 * @description Whether the service setting of the handler DelegateWithItsOwnSetting logs issues in the running test.
	 */
	private static Boolean delegateSettingLogsIssues = false;

	/**
	 * @description Registers a mock response for the DefaultOutboundHandler with the given parameters.
	 *
	 * @param body The JSON response body
	 * @param statusCode The HTTP status code
	 * @param status The HTTP status text
	 */
	private static void registerMock(String body, Integer statusCode, String status)
	{
		API_MockFactory.forService(HANDLER_SERVICE)
				.body(body).statusCode(statusCode).status(status).register();
	}

	/**
	 * @description Registers a success mock for the DefaultOutboundHandler.
	 */
	private static void registerSuccessMock()
	{
		registerMock(RESPONSE_BODY, API_Base.HTTP_OK, 'OK');
	}

	/**
	 * @description Tests that a GET request executes successfully.
	 */
	@IsTest
	private static void shouldExecuteGetRequest()
	{
		registerSuccessMock();

		HttpResponse response = assertSend(UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH), API_Base.HTTP_OK);

		Assert.areEqual(RESPONSE_BODY, response.getBody(), 'Body should match');
	}

	/**
	 * @description Tests that a POST request serializes an Object body as JSON.
	 */
	@IsTest
	private static void shouldExecutePostWithObjectBody()
	{
		registerSuccessMock();

		Map<String, Object> payload = new Map<String, Object> {'name' => 'Acme'};
		UTIL_HttpClient.RequestBuilder builder = UTIL_HttpClient.post(TEST_CREDENTIAL, TEST_PATH).body(payload);
		assertSend(builder, API_Base.HTTP_OK);
		Assert.isNotNull(builder.handlerInstance.result.requestBody, 'Request body should be captured');
		Assert.isTrue(builder.handlerInstance.result.requestBody.contains('Acme'), 'Request body should contain serialized payload');
	}

	/**
	 * @description Tests that a POST request sends a raw string body.
	 */
	@IsTest
	private static void shouldExecutePostWithStringBody()
	{
		registerSuccessMock();
		assertSend(UTIL_HttpClient.post(TEST_CREDENTIAL, TEST_PATH).body('{"raw":"data"}'), API_Base.HTTP_OK);
	}

	/**
	 * @description Tests that a PUT request executes successfully.
	 */
	@IsTest
	private static void shouldExecutePutRequest()
	{
		registerSuccessMock();
		assertSend(UTIL_HttpClient.put(TEST_CREDENTIAL, TEST_PATH).body('{"update":"data"}'), API_Base.HTTP_OK);
	}

	/**
	 * @description Tests that a DELETE request executes successfully.
	 */
	@IsTest
	private static void shouldExecuteDeleteRequest()
	{
		registerSuccessMock();
		assertSend(UTIL_HttpClient.del(TEST_CREDENTIAL, TEST_PATH), API_Base.HTTP_OK);
	}

	/**
	 * @description Tests that a PATCH request executes successfully.
	 */
	@IsTest
	private static void shouldExecutePatchRequest()
	{
		registerSuccessMock();
		assertSend(UTIL_HttpClient.patch(TEST_CREDENTIAL, TEST_PATH).body('{"patch":"data"}'), API_Base.HTTP_OK);
	}

	/**
	 * @description Tests that a custom header is applied to the request.
	 */
	@IsTest
	private static void shouldApplyCustomHeader()
	{
		registerSuccessMock();
		assertSend(UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH).header('X-Custom-Header', 'custom-value'), API_Base.HTTP_OK);
	}

	/**
	 * @description Tests that multiple headers are applied to the request.
	 */
	@IsTest
	private static void shouldApplyMultipleHeaders()
	{
		registerSuccessMock();

		Map<String, String> customHeaders = new Map<String, String>
		{
				'X-Header-One' => 'value1',
				'X-Header-Two' => 'value2'
		};

		assertSend(UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH).headers(customHeaders), API_Base.HTTP_OK);
	}

	/**
	 * @description Tests that query parameters are appended to the URL.
	 */
	@IsTest
	private static void shouldAppendQueryParameters()
	{
		registerSuccessMock();
		assertSend(UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH).queryParam('q', 'search term').queryParam('limit', '10'), API_Base.HTTP_OK);
	}

	/**
	 * @description Tests that path parameters substitute placeholders in the URL.
	 */
	@IsTest
	private static void shouldSubstitutePathParameters()
	{
		registerSuccessMock();
		assertSend(UTIL_HttpClient.get(TEST_CREDENTIAL, '/accounts/{accountId}').pathParam('accountId', 'ABC123'), API_Base.HTTP_OK);
	}

	/**
	 * @description Tests that the request timeout is applied.
	 */
	@IsTest
	private static void shouldApplyTimeout()
	{
		registerSuccessMock();
		assertSend(UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH).timeout(60000), API_Base.HTTP_OK);
	}

	/**
	 * @description Tests the asString() terminal method.
	 */
	@IsTest
	private static void shouldReturnBodyAsString()
	{
		registerSuccessMock();

		UTIL_HttpClient.RequestBuilder builder = UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH);

		Test.startTest();
		String responseBody = builder.asString();
		Test.stopTest();

		assertNotAborted(builder);
		Assert.areEqual(RESPONSE_BODY, responseBody, 'Body string should match response');
	}

	/**
	 * @description Tests the asMap() terminal method.
	 */
	@IsTest
	private static void shouldDeserializeAsMap()
	{
		registerSuccessMock();

		UTIL_HttpClient.RequestBuilder builder = UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH);

		Test.startTest();
		Map<String, Object> result = builder.asMap();
		Test.stopTest();

		assertNotAborted(builder);
		Assert.areEqual('ok', result.get('status'), 'Status field should be ok');
		Assert.areEqual('12345', result.get('id'), 'Id field should match');
	}

	/**
	 * @description Tests the deserialize(Type) terminal method.
	 */
	@IsTest
	private static void shouldDeserializeAsType()
	{
		registerSuccessMock();

		UTIL_HttpClient.RequestBuilder builder = UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH);

		Test.startTest();
		ResponseDTO result = (ResponseDTO)builder.deserialize(ResponseDTO.class);
		Test.stopTest();

		assertNotAborted(builder);
		Assert.areEqual('ok', result.status, 'Status field should be ok');
		Assert.areEqual('12345', result.id, 'Id field should match');
	}

	/**
	 * @description Tests that a ApiCall__c record is created after execution.
	 */
	@IsTest
	private static void shouldLogToApiCall()
	{
		registerSuccessMock();

		UTIL_HttpClient.RequestBuilder builder = UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH);
		assertSend(builder);

		ApiCall__c apiCall = builder.handlerInstance.apiCall;
		Assert.isNotNull(apiCall.Id, 'API call record should be inserted');
		Assert.areEqual(UTIL_HttpClient.DefaultOutboundHandler.class.getName(), apiCall.ServiceName__c, 'Service should be UTIL_HttpClient.Handler');
		Assert.areEqual(SEL_ApiCall.TYPE_OUTBOUND, apiCall.Direction__c, 'Type should be Outbound');
	}

	/**
	 * @description Tests that logging is skipped when skipLogging() is configured.
	 */
	@IsTest
	private static void shouldSkipLoggingWhenConfigured()
	{
		registerSuccessMock();

		UTIL_HttpClient.RequestBuilder builder = UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH).skipLogging();
		assertSend(builder);

		Assert.isNull(builder.handlerInstance.apiCall.Id, 'API call record should not be persisted');
	}

	/**
	 * @description Tests that the correlation id given to a call is stored as a logger context the logger reads back:
	 * hydrating the stored document restores that correlation.
	 */
	@IsTest
	private static void shouldStoreTheCorrelationInAReadableLoggerContext()
	{
		registerSuccessMock();
		String correlationId = UTIL_Random.randomUUID();

		UTIL_HttpClient.RequestBuilder builder = UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH).withCorrelationId(correlationId);
		assertSend(builder);

		LOG_Builder.setCorrelationId(null);
		LOG_Builder.hydrateContext(builder.handlerInstance.apiCall.LoggerContext__c);
		Assert.areEqual(correlationId, LOG_Builder.correlationId, 'The stored logger context must hydrate to the correlation the call was built with');
	}

	/**
	 * @description Tests that the triggering record ID is set on the API call record.
	 */
	@IsTest
	private static void shouldSetTriggeringRecordId()
	{
		registerSuccessMock();

		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).build();

		UTIL_HttpClient.RequestBuilder builder = UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH).withTriggeringRecord(record.Id);
		assertSend(builder);

		Assert.areEqual
				(
						String.valueOf(record.Id),
						builder.handlerInstance.apiCall.TriggeringRecordId__c,
						'Triggering record ID should be set'
				);
	}

	/**
	 * @description Tests credential() overrides the initial credential.
	 */
	@IsTest
	private static void shouldOverrideCredential()
	{
		registerSuccessMock();
		assertSend(UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH).credential('OverrideCredential'), API_Base.HTTP_OK);
	}

	/**
	 * @description Two calls on one credential that name different circuit breakers keep separate breakers: the call whose
	 * breaker is open is refused without being sent, and its error line names that breaker, while the other call is sent.
	 */
	@IsTest
	private static void shouldKeepSeparateBreakersForDifferentNamesOnOneCredential()
	{
		if(!UTIL_Cache.isOrgAllocated())
		{
			return;
		}

		registerSuccessMock();
		String openBreakerName = UTIL_Random.randomAlphanumeric(RANDOM_BREAKER_NAME_LENGTH);
		String closedBreakerName = UTIL_Random.randomAlphanumeric(RANDOM_BREAKER_NAME_LENGTH);
		UTIL_CircuitBreaker.monitor(openBreakerName).forceOpen();

		UTIL_HttpClient.RequestBuilder sentCall = UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH).withCircuitBreaker(closedBreakerName);
		UTIL_HttpClient.RequestBuilder refusedCall = UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH).withCircuitBreaker(openBreakerName);

		Test.startTest();
		HttpResponse response = sentCall.send();
		refusedCall.send();
		Test.stopTest();

		assertNotAborted(sentCall);
		Assert.areEqual(API_Base.HTTP_OK, response.getStatusCode(), 'Expected the call on the closed breaker to be sent, got ' + response.getStatusCode());
		List<String> errors = refusedCall.handlerInstance.result.errors;
		Assert.isTrue(errors.contains(buildOpenBreakerLine(openBreakerName)), 'Expected the call to be refused by breaker ' + openBreakerName + ', got ' + errors);
	}

	/**
	 * @description Two calls on different credentials that name the same circuit breaker share it: once that breaker is
	 * open, both are refused without being sent, though neither credential's own breaker is open.
	 */
	@IsTest
	private static void shouldShareOneNamedBreakerAcrossCredentials()
	{
		if(!UTIL_Cache.isOrgAllocated())
		{
			return;
		}

		registerSuccessMock();
		String sharedBreakerName = UTIL_Random.randomAlphanumeric(RANDOM_BREAKER_NAME_LENGTH);
		UTIL_CircuitBreaker.monitor(sharedBreakerName).forceOpen();

		UTIL_HttpClient.RequestBuilder firstCall = UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH).withCircuitBreaker(sharedBreakerName);
		UTIL_HttpClient.RequestBuilder secondCall = UTIL_HttpClient.get(OTHER_CREDENTIAL, TEST_PATH).withCircuitBreaker(sharedBreakerName);

		Test.startTest();
		firstCall.send();
		secondCall.send();
		Test.stopTest();

		String expectedLine = buildOpenBreakerLine(sharedBreakerName);
		List<String> firstErrors = firstCall.handlerInstance.result.errors;
		List<String> secondErrors = secondCall.handlerInstance.result.errors;
		Assert.isTrue(firstErrors.contains(expectedLine), 'Expected the first credential\'s call to be refused, got ' + firstErrors);
		Assert.isTrue(secondErrors.contains(expectedLine), 'Expected the second credential\'s call to be refused, got ' + secondErrors);
	}

	/**
	 * @description A call that enables the circuit breaker without a name uses the credential's own breaker,
	 * and its error line names the credential; enabling it without a name after giving one drops the name given.
	 */
	@IsTest
	private static void shouldUseTheCredentialsBreakerWithoutAName()
	{
		if(!UTIL_Cache.isOrgAllocated())
		{
			return;
		}

		registerSuccessMock();
		UTIL_CircuitBreaker.monitor(TEST_CREDENTIAL).forceOpen();
		String droppedBreakerName = UTIL_Random.randomAlphanumeric(RANDOM_BREAKER_NAME_LENGTH);

		UTIL_HttpClient.RequestBuilder unnamedCall = UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH).withCircuitBreaker();
		UTIL_HttpClient.RequestBuilder renamedCall = UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH).withCircuitBreaker(droppedBreakerName).withCircuitBreaker();

		Test.startTest();
		unnamedCall.send();
		renamedCall.send();
		Test.stopTest();

		String expectedLine = buildOpenBreakerLine(TEST_CREDENTIAL);
		List<String> unnamedErrors = unnamedCall.handlerInstance.result.errors;
		List<String> renamedErrors = renamedCall.handlerInstance.result.errors;
		Assert.isTrue(unnamedErrors.contains(expectedLine), 'Expected the unnamed call to be refused by the credential\'s breaker, got ' + unnamedErrors);
		Assert.isTrue(renamedErrors.contains(expectedLine), 'Expected the name given first to be dropped, got ' + renamedErrors);
	}

	/**
	 * @description A call made through useHandler(...) that names a circuit breaker uses that breaker instead of the
	 * handler's own: once the named breaker is open, the handler's call is refused without being sent.
	 */
	@IsTest
	private static void shouldUseTheNamedBreakerForADelegatedCall()
	{
		if(!UTIL_Cache.isOrgAllocated())
		{
			return;
		}

		String breakerName = UTIL_Random.randomAlphanumeric(RANDOM_BREAKER_NAME_LENGTH);
		UTIL_CircuitBreaker.monitor(breakerName).forceOpen();

		UTIL_HttpClient.RequestBuilder delegatedCall = UTIL_HttpClient.useHandler(TestMockedHandler.class).withCircuitBreaker(breakerName);

		Test.startTest();
		delegatedCall.send();
		Test.stopTest();

		List<String> errors = delegatedCall.handlerInstance.result.errors;
		Assert.isTrue(errors.contains(buildOpenBreakerLine(breakerName)), 'Expected the delegated call to be refused by breaker ' + breakerName + ', got ' + errors);
	}

	/**
	 * @description Tests that linear backoff configuration is applied.
	 */
	@IsTest
	private static void shouldApplyLinearBackoffConfig()
	{
		registerSuccessMock();

		UTIL_HttpClient.RequestBuilder builder = UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH).withRetry(3, 30);
		assertSend(builder);

		Assert.isNotNull(builder.handlerInstance, 'Handler should be present');
		Assert.areEqual(3, builder.handlerInstance.apiCall.MaxRetries__c, 'Max retries should match configured value');
	}

	/**
	 * @description Tests that exponential backoff configuration is applied.
	 */
	@IsTest
	private static void shouldApplyExponentialBackoffConfig()
	{
		registerSuccessMock();

		UTIL_HttpClient.RequestBuilder builder = UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH).withExponentialBackoff(3, 10);
		assertSend(builder);

		Assert.isNotNull(builder.handlerInstance, 'Handler should be present');
		Assert.areEqual(3, builder.handlerInstance.apiCall.MaxRetries__c, 'Max retries should match configured value');
	}

	/**
	 * @description Tests that withParameter and withParameters set request parameters.
	 */
	@IsTest
	private static void shouldSetRequestParameters()
	{
		registerSuccessMock();

		UTIL_HttpClient.RequestBuilder builder = UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH)
				.withParameter('key1', 'value1')
				.withParameters(new Map<String, String> {'key2' => 'value2'});
		assertSend(builder);

		String parameters = builder.handlerInstance.apiCall.RequestParameters__c;
		Assert.isTrue(String.isNotBlank(parameters), 'Request parameters should be set');
		Assert.isTrue(parameters.contains('key1'), 'Should contain key1 parameter');
		Assert.isTrue(parameters.contains('value1'), 'Should contain value1');
		Assert.isTrue(parameters.contains('key2'), 'Should contain key2 parameter');
		Assert.isTrue(parameters.contains('value2'), 'Should contain value2');
	}

	/**
	 * @description Tests that a single request replacement token transforms the request body.
	 */
	@IsTest
	private static void shouldApplyRequestReplacementToken()
	{
		registerSuccessMock();

		UTIL_HttpClient.RequestBuilder builder = UTIL_HttpClient.post(TEST_CREDENTIAL, TEST_PATH)
				.body('{"currencyIsoCode":"USD"}')
				.replaceRequestToken('currencyIsoCode', 'currency');
		assertSend(builder);

		Assert.isTrue(builder.handlerInstance.result.requestBody.contains('"currency"'), 'Request body should contain replaced token');
		Assert.isFalse(builder.handlerInstance.result.requestBody.contains('currencyIsoCode'), 'Request body should not contain original token');
	}

	/**
	 * @description Tests that multiple request replacement tokens transform the request body.
	 */
	@IsTest
	private static void shouldApplyMultipleRequestReplacementTokens()
	{
		registerSuccessMock();

		Map<String, String> tokens = new Map<String, String>
		{
				'currencyIsoCode' => 'currency',
				'groupName' => 'group'
		};

		UTIL_HttpClient.RequestBuilder builder = UTIL_HttpClient.post(TEST_CREDENTIAL, TEST_PATH)
				.body('{"currencyIsoCode":"USD","groupName":"A"}')
				.replaceRequestTokens(tokens);
		assertSend(builder);

		Assert.isTrue(builder.handlerInstance.result.requestBody.contains('"currency"'), 'Should replace currencyIsoCode');
		Assert.isTrue(builder.handlerInstance.result.requestBody.contains('"group"'), 'Should replace groupName');
	}

	/**
	 * @description Tests that a single response replacement token transforms the response body.
	 */
	@IsTest
	private static void shouldApplyResponseReplacementToken()
	{
		API_MockFactory.MockResponse mock = new API_MockFactory.MockResponse();
		mock.statusCode = API_Base.HTTP_OK;
		mock.status = 'OK';
		mock.body = '{"currency":"USD"}';

		UTIL_HttpClient.RequestBuilder builder = UTIL_HttpClient.post(TEST_CREDENTIAL, TEST_PATH)
				.body('{}')
				.replaceResponseToken('currency', 'currencyIsoCode')
				.withMockResponse(mock);

		Test.startTest();
		String responseBody = builder.asString();
		Test.stopTest();

		assertNotAborted(builder);
		Assert.isTrue(responseBody.contains('currencyIsoCode'), 'Response body should contain replaced token');
		Assert.isFalse(responseBody.contains('"currency"'), 'Response body should not contain original token');
	}

	/**
	 * @description Tests that multiple response replacement tokens transform the response body.
	 */
	@IsTest
	private static void shouldApplyMultipleResponseReplacementTokens()
	{
		API_MockFactory.MockResponse mock = new API_MockFactory.MockResponse();
		mock.statusCode = API_Base.HTTP_OK;
		mock.status = 'OK';
		mock.body = '{"currency":"USD","group":"A"}';

		Map<String, String> tokens = new Map<String, String>
		{
				'currency' => 'currencyIsoCode',
				'group' => 'groupName'
		};

		UTIL_HttpClient.RequestBuilder builder = UTIL_HttpClient.post(TEST_CREDENTIAL, TEST_PATH)
				.body('{}')
				.replaceResponseTokens(tokens)
				.withMockResponse(mock);

		Test.startTest();
		String responseBody = builder.asString();
		Test.stopTest();

		assertNotAborted(builder);
		Assert.isTrue(responseBody.contains('currencyIsoCode'), 'Should replace currency');
		Assert.isTrue(responseBody.contains('groupName'), 'Should replace group');
	}

	/**
	 * @description Tests that request tokens gracefully handle an empty body.
	 */
	@IsTest
	private static void shouldHandleRequestTokensWithNoBody()
	{
		registerSuccessMock();
		assertSend(UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH).replaceRequestToken('currencyIsoCode', 'currency'), API_Base.HTTP_OK);
	}

	/**
	 * @description Tests that response tokens are not applied on a failed response (500).
	 */
	@IsTest
	private static void shouldNotApplyResponseTokensOnFailure()
	{
		API_MockFactory.MockResponse mock = new API_MockFactory.MockResponse();
		mock.statusCode = API_Base.HTTP_INTERNAL_SERVER_ERROR;
		mock.status = 'Internal Server Error';
		mock.body = '{"currency":"USD"}';

		HttpResponse response = assertSend
				(
						UTIL_HttpClient.post(TEST_CREDENTIAL, TEST_PATH)
								.body('{}')
								.replaceResponseToken('currency', 'currencyIsoCode')
								.withMockResponse(mock),
						API_Base.HTTP_INTERNAL_SERVER_ERROR
				);

		Assert.isTrue(response.getBody().contains('"currency"'), 'Response tokens should not be applied on failure');
	}

	/**
	 * @description Tests that an empty deserialized query parameter map returns null.
	 */
	@IsTest
	private static void shouldReturnNullForEmptyQueryParameterMap()
	{
		registerSuccessMock();
		assertSend(UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH).withParameter(UTIL_HttpClient.KEY_QUERY_PARAMETERS, '{}'), API_Base.HTTP_OK);
	}

	/**
	 * @description Tests that withIdempotencyKey() passes the explicit key through to the API call.
	 */
	@IsTest
	private static void shouldPassExplicitIdempotencyKeyToApiCall()
	{
		registerSuccessMock();
		String expectedKey = 'order-12345';

		UTIL_HttpClient.RequestBuilder builder = UTIL_HttpClient.post(TEST_CREDENTIAL, TEST_PATH)
				.body('{"amount":100}')
				.withIdempotencyKey(expectedKey);
		assertSend(builder);

		Assert.areEqual(expectedKey, builder.handlerInstance.apiCall.IdempotencyKey__c, 'Explicit idempotency key should be set on ApiCall');
		Assert.areEqual(expectedKey, builder.handlerInstance.request.getHeader(API_Base.HEADER_IDEMPOTENCY_KEY), 'Explicit idempotency key should be sent as HTTP header');
	}

	/**
	 * @description Executes the request within a Test.startTest/stopTest boundary and asserts
	 * the handler was not unexpectedly aborted during validation.
	 *
	 * @param builder The configured request builder
	 *
	 * @return The HTTP response from the callout
	 */
	private static HttpResponse assertSend(UTIL_HttpClient.RequestBuilder builder)
	{
		Test.startTest();
		HttpResponse response = builder.send();
		Test.stopTest();
		assertNotAborted(builder);
		return response;
	}

	/**
	 * @description Executes the request, asserts not aborted, and verifies the expected HTTP status code.
	 *
	 * @param builder The configured request builder
	 * @param expectedStatusCode The expected HTTP status code
	 *
	 * @return The HTTP response from the callout
	 */
	private static HttpResponse assertSend(UTIL_HttpClient.RequestBuilder builder, Integer expectedStatusCode)
	{
		HttpResponse response = assertSend(builder);
		Assert.areEqual(expectedStatusCode, response.getStatusCode(), 'Expected HTTP ' + expectedStatusCode);
		return response;
	}

	/**
	 * @description Asserts that the handler was not unexpectedly aborted during validation.
	 * Surfaces the actual abort reason instead of a cryptic NullPointerException on the response.
	 *
	 * @param builder The request builder after send() has been called
	 */
	private static void assertNotAborted(UTIL_HttpClient.RequestBuilder builder)
	{
		Assert.isFalse(builder.handlerInstance.result.isAborted, 'Call was unexpectedly aborted: ' + builder.handlerInstance.result.errors);
	}

	/**
	 * @description The error line a call refused by an open circuit breaker carries.
	 *
	 * @param breakerName The circuit breaker the line names
	 *
	 * @return The labelled line naming that breaker.
	 */
	private static String buildOpenBreakerLine(String breakerName)
	{
		return String.format(System.Label.OutboundCall_CircuitOpen, new List<Object> {breakerName});
	}

	/**
	 * @description A saved call row built by hand that names a handler to hand the call to, and whose saved parameters
	 * hold a hidden value, is not handed over and not sent. Only a row built by hand carries the handler's name: a real
	 * call made through useHandler(...) saves its row under the handler's own name (see the test
	 * shouldRefuseTheRetryOfARealDelegatedCallAndLogAnIssueWhenTheHandlersSettingDoes).
	 *
	 * The row starts as the client's own builder saves a call at Retry; the handler's name is then added to its
	 * parameters.
	 *
	 * The handler's process() is never called. The call ends Aborted with no retry time and the reason as
	 * its error. Its stored parameters, its HTTP method and its maximum number of retries stay as they were. The refusal
	 * writes no issue: the call's own choice to log an issue sits inside the parameters that were refused.
	 */
	@IsTest
	private static void shouldNotDelegateAHandBuiltCallRowWhoseParametersHoldAHiddenValue()
	{
		ApiCall__c savedCall = saveClientCallAtRetry();
		DTO_NameValues savedInputs = (DTO_NameValues)new DTO_NameValues().deserialize(savedCall.RequestParameters__c);
		savedInputs.add(UTIL_HttpClient.KEY_API_HANDLER_NAME, CountingDelegate.class.getName());
		savedCall.RequestParameters__c = savedInputs.serialize();
		ApiCall__c beforeTheRun = markAsHoldingAHiddenValue(savedCall);
		Integer requestsBefore = API_MockFactory.getInvocationCount(HANDLER_SERVICE);
		Integer issuesBefore = new SEL_ApiIssue().count();

		Test.startTest();
		API_Dispatcher.execute(new List<ApiCall__c> {beforeTheRun});
		Integer calloutsMade = UTIL_Limits.callouts().used();
		Test.stopTest();

		Assert.areEqual(0, delegateProcessCount, 'Expected the call never to be handed to the handler');
		Assert.areEqual(requestsBefore, API_MockFactory.getInvocationCount(HANDLER_SERVICE), 'Expected no request to reach the service');
		assertRefusedWithoutAnIssue(beforeTheRun, calloutsMade, issuesBefore);
	}

	/**
	 * @description A call of the client with no handler to hand it to is saved at Retry by its first run, through the
	 * client's own builder: a GET with a maximum of three retries that asks for an issue when it fails. Its saved
	 * parameters are then marked as holding a hidden value.
	 *
	 * When the dispatcher runs it again, it is not sent. It ends
	 * Aborted with no retry time and the reason as its error. Its parameters stay as they were, it stays a GET and it
	 * keeps its maximum of three retries. The refusal writes no issue, because the call's choice to log one sits inside
	 * the refused parameters.
	 */
	@IsTest
	private static void shouldNotSendAStoredClientCallWhoseParametersHoldAHiddenValue()
	{
		ApiCall__c beforeTheRun = markAsHoldingAHiddenValue(saveClientCallAtRetry());
		Integer requestsBefore = API_MockFactory.getInvocationCount(HANDLER_SERVICE);
		Integer issuesBefore = new SEL_ApiIssue().count();

		Test.startTest();
		API_Dispatcher.execute(new List<ApiCall__c> {beforeTheRun});
		Integer calloutsMade = UTIL_Limits.callouts().used();
		Test.stopTest();

		Assert.areEqual(requestsBefore, API_MockFactory.getInvocationCount(HANDLER_SERVICE), 'Expected no request to reach the service');
		assertRefusedWithoutAnIssue(beforeTheRun, calloutsMade, issuesBefore);
		Assert.areEqual(API_Base.toHttpString(API_Base.HttpMethod.GET), beforeTheRun.HttpMethod__c, 'Expected the first run to save the call as a GET, got '
				+ beforeTheRun.HttpMethod__c);
		Assert.areEqual(CLIENT_RETRY_BUDGET, beforeTheRun.MaxRetries__c.intValue(), 'Expected the first run to save a maximum of ' + CLIENT_RETRY_BUDGET + ' retries, got '
				+ beforeTheRun.MaxRetries__c);
	}

	/**
	 * @description A real call made through useHandler(...) fails into Retry, and its handler's service setting logs
	 * issues. The saved row is then marked as holding a hidden value and run again from the row. It is not sent, it ends
	 * Aborted, and the refusal writes one issue that says why, because the handler's own setting logs issues. The
	 * first run has already written its own issue.
	 *
	 * The test also shows how the client saves such a call: under the handler's name, with only the caller's own
	 * parameters. The row keeps no handler name and no choice to log an issue, so its retry goes straight to the handler,
	 * which refuses it.
	 */
	@IsTest
	private static void shouldRefuseTheRetryOfARealDelegatedCallAndLogAnIssueWhenTheHandlersSettingDoes()
	{
		assertTheRetryOfARealDelegatedCallIsRefused(true, 1);
	}

	/**
	 * @description The same real call made through useHandler(...), when its handler's service setting does not log
	 * issues: the retry run from the saved row is not sent, it ends Aborted, and no issue is written.
	 */
	@IsTest
	private static void shouldRefuseTheRetryOfARealDelegatedCallWithoutAnIssueWhenTheHandlersSettingLogsNone()
	{
		assertTheRetryOfARealDelegatedCallIsRefused(false, 0);
	}

	/**
	 * @description Makes a real call through useHandler(...) that is answered with a 429, so it is saved at Retry. Checks
	 * how the row was saved, marks it as holding a hidden value, and runs it again from the row, loaded as the
	 * framework's own selector loads it. Then checks that it was refused for a hidden value, with an issue only when the
	 * handler's setting logs issues.
	 *
	 * @param handlerLogsIssues Whether the service setting of the handler logs issues.
	 * @param issuesTheRefusalWrites How many issues the refusal is expected to write.
	 */
	private static void assertTheRetryOfARealDelegatedCallIsRefused(Boolean handlerLogsIssues, Integer issuesTheRefusalWrites)
	{
		delegateSettingLogsIssues = handlerLogsIssues;
		String handlerName = DelegateWithItsOwnSetting.class.getName();
		API_MockFactory.forService(handlerName).body(RESPONSE_BODY).statusCode(API_Base.HTTP_TOO_MANY_REQUESTS).status(TOO_MANY_REQUESTS_STATUS).register();

		UTIL_HttpClient.useHandler(DelegateWithItsOwnSetting.class).withParameter(DELEGATE_PARAMETER_NAME, UTIL_Random.randomName()).send();

		List<ApiCall__c> savedCalls = SEL_ApiCall.assertServiceRetrying(handlerName);
		Assert.areEqual(1, savedCalls.size(), 'Expected one row saved at Retry under the handler\'s name, got ' + savedCalls.size());
		DTO_NameValues savedInputs = (DTO_NameValues)new DTO_NameValues().deserialize(savedCalls[0].RequestParameters__c);
		Assert.isTrue(savedInputs.exists(DELEGATE_PARAMETER_NAME), 'Expected the row to keep the caller\'s own parameter, got ' + savedCalls[0].RequestParameters__c);
		Assert.isFalse(savedInputs.exists(UTIL_HttpClient.KEY_API_HANDLER_NAME), 'Expected the row to keep no handler name, got ' + savedCalls[0].RequestParameters__c);
		Assert.isFalse(savedInputs.exists(UTIL_HttpClient.KEY_LOG_FAILURES), 'Expected the row to keep no choice to log an issue, got ' + savedCalls[0].RequestParameters__c);
		Integer issuesBefore = new SEL_ApiIssue().count();
		Assert.areEqual(handlerLogsIssues ? 1 : 0, issuesBefore,
				'Expected the first run to write its own issue exactly when the handler\'s setting logs issues, got ' + issuesBefore);

		markAsHoldingAHiddenValue(savedCalls[0]);
		ApiCall__c beforeTheRun = readEveryField(savedCalls[0].Id);
		Integer requestsBefore = API_MockFactory.getInvocationCount(handlerName);

		Test.startTest();
		API_Dispatcher.execute(new List<ApiCall__c> {(ApiCall__c)new SEL_ApiCall().findById(savedCalls[0].Id)});
		Integer calloutsMade = UTIL_Limits.callouts().used();
		Test.stopTest();

		Assert.areEqual(0, calloutsMade, 'Expected no callout');
		Assert.areEqual(requestsBefore, API_MockFactory.getInvocationCount(handlerName), 'Expected no request to reach the service');
		ApiCall__c refusedCall = readEveryField(beforeTheRun.Id);
		Assert.areEqual(SEL_ApiCall.STATUS_ABORTED, refusedCall.Status__c, 'Expected the call to end Aborted, got ' + refusedCall.Status__c + ': ' + refusedCall.ErrorMessages__c);
		Assert.isNull(refusedCall.NextRetry__c, 'Expected no retry time, got ' + refusedCall.NextRetry__c);
		Assert.areEqual(beforeTheRun.Retries__c, refusedCall.Retries__c, 'Expected the retry count to stay as it was, got ' + refusedCall.Retries__c);
		Assert.areEqual(buildHiddenValueNotSentText(), refusedCall.ErrorMessages__c.split(UTIL_String.LF)[0], 'Expected the first error line to say why');
		Assert.areEqual(beforeTheRun.RequestParameters__c, refusedCall.RequestParameters__c, 'Expected the stored parameters to stay as they were');

		List<ApiIssue__c> issues = new SEL_ApiIssue().findUnresolvedByService(handlerName);
		Integer issuesSayingWhy = countIssuesSayingWhy(issues);
		Assert.areEqual(issuesTheRefusalWrites, issuesSayingWhy, 'Expected an issue that says why only when the handler\'s setting logs issues, got ' + issuesSayingWhy
				+ ' of ' + issues.size() + ' issues, after ' + issuesBefore + ' before the run');
		Assert.areEqual(issuesBefore + issuesSayingWhy, issues.size(), 'Expected the refusal to add only the issue that says why, got ' + issues.size()
				+ ' issues after ' + issuesBefore);
	}

	/**
	 * @description Saves a call of the client at Retry through the client's own builder, so its parameters are written
	 * as the client writes them: a GET with a maximum of three retries and a wait of 30 seconds, which asks for an issue
	 * when it fails.
	 *
	 * The external system answers 429, so the call is not sent again at once and a retry is scheduled. This first run
	 * already writes an issue, because the call asks for one.
	 *
	 * @return The saved call, read back with every field.
	 */
	private static ApiCall__c saveClientCallAtRetry()
	{
		registerMock(RESPONSE_BODY, API_Base.HTTP_TOO_MANY_REQUESTS, TOO_MANY_REQUESTS_STATUS);
		UTIL_HttpClient.RequestBuilder builder = UTIL_HttpClient.get(TEST_CREDENTIAL, TEST_PATH)
				.withRetry(CLIENT_RETRY_BUDGET, RETRY_BACKOFF_SECONDS)
				.onFailure(UTIL_HttpClient.FailureAction.RETRY_THEN_LOG);
		builder.send();

		ApiCall__c savedCall = readEveryField(builder.handlerInstance.apiCall.Id);
		Assert.areEqual(SEL_ApiCall.STATUS_RETRY, savedCall.Status__c, 'Expected the first run to save the call at Retry, got ' + savedCall.Status__c + ': '
				+ savedCall.ErrorMessages__c);
		return savedCall;
	}

	/**
	 * @description Marks a saved call as one whose parameters a masking rule hid: its Reusable Data Protection field says
	 * `Masked`. It is saved in system mode, because the field is read-only for users. The call's other values in memory
	 * are saved with it.
	 *
	 * @param savedCall The saved call to mark.
	 *
	 * @return The call read back with every field.
	 */
	@SuppressWarnings('PMD.KernSecurityBypassCallSite')
	private static ApiCall__c markAsHoldingAHiddenValue(ApiCall__c savedCall)
	{
		savedCall.ReusableDataProtection__c = UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED;
		DML_Builder.newTransaction().withSystemMode().doUpdate(savedCall).execute();
		ApiCall__c markedCall = readEveryField(savedCall.Id);
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED, markedCall.ReusableDataProtection__c, 'Expected the call to read Masked, got '
				+ markedCall.ReusableDataProtection__c);
		return markedCall;
	}

	/**
	 * @description Reads a call back with every field, as a record-triggered flow holds it.
	 *
	 * The fields are named one by one, from the object's full field list. A query that selects all fields leaves out each
	 * field the running user cannot read. A package build runs its tests as a user who cannot read the package's own
	 * fields. The selector reads in system mode, so every named field is returned.
	 *
	 * @param callId The call to read.
	 *
	 * @return The call with every field.
	 */
	private static ApiCall__c readEveryField(Id callId)
	{
		return (ApiCall__c)new SEL_ApiCall().query
				.fields(UTIL_SObjectDescribe.getObjectFieldMap(ApiCall__c.SObjectType).values())
				.condition(ApiCall__c.Id).equals(callId)
				.getFirst();
	}

	/**
	 * @description The text a call refused for a hidden value carries as its first error line: the label for a call not
	 * sent, filled with the label that says why.
	 *
	 * @return The labelled text.
	 */
	private static String buildHiddenValueNotSentText()
	{
		return String.format(System.Label.OutboundCall_HiddenValueNotSent, new List<Object> {System.Label.HiddenValue_Reason});
	}

	/**
	 * @description Checks that a stored call of the client was refused for a hidden value: no callout, the stored call
	 * Aborted with no retry time, the reason as its error, and its parameters, HTTP method and maximum number of retries
	 * as they were. The refusal writes no issue: the issues are the ones the first run wrote, and none says why the call
	 * was refused.
	 *
	 * @param beforeTheRun The call as it was saved.
	 * @param calloutsMade The number of callouts the run made.
	 * @param issuesBefore The number of issues before the run.
	 */
	private static void assertRefusedWithoutAnIssue(ApiCall__c beforeTheRun, Integer calloutsMade, Integer issuesBefore)
	{
		Assert.areEqual(0, calloutsMade, 'Expected no callout');
		ApiCall__c refusedCall = readEveryField(beforeTheRun.Id);
		Assert.areEqual(SEL_ApiCall.STATUS_ABORTED, refusedCall.Status__c, 'Expected the call to end Aborted, got ' + refusedCall.Status__c + ': ' + refusedCall.ErrorMessages__c);
		Assert.isNull(refusedCall.NextRetry__c, 'Expected no retry time, got ' + refusedCall.NextRetry__c);
		Assert.areEqual(beforeTheRun.Retries__c, refusedCall.Retries__c, 'Expected the retry count to stay as it was, got ' + refusedCall.Retries__c);
		Assert.areEqual(buildHiddenValueNotSentText(), refusedCall.ErrorMessages__c.split(UTIL_String.LF)[0], 'Expected the first error line to say why');
		Assert.areEqual(beforeTheRun.RequestParameters__c, refusedCall.RequestParameters__c, 'Expected the stored parameters to stay as they were');
		Assert.areEqual(beforeTheRun.HttpMethod__c, refusedCall.HttpMethod__c, 'Expected the HTTP method to stay as it was, got ' + refusedCall.HttpMethod__c);
		Assert.areEqual(beforeTheRun.MaxRetries__c, refusedCall.MaxRetries__c, 'Expected the maximum number of retries to stay as it was, got ' + refusedCall.MaxRetries__c);
		List<ApiIssue__c> issues = new SEL_ApiIssue().getAll();
		Assert.areEqual(issuesBefore, issues.size(), 'Expected the refusal to write no issue, got ' + issues.size() + ' issues after ' + issuesBefore);
		Assert.areEqual(0, countIssuesSayingWhy(issues), 'Expected no issue to say why the call was refused');
	}

	/**
	 * @description Counts how often the issues' error text says a call was refused for a hidden value. An issue says it
	 * once at most, so this is the number of issues that say it.
	 *
	 * @param issues The issues to look at.
	 *
	 * @return How many times their error text says so.
	 */
	private static Integer countIssuesSayingWhy(List<ApiIssue__c> issues)
	{
		List<String> errorTexts = new List<String>();
		for(ApiIssue__c issue : issues)
		{
			errorTexts.add(issue.ErrorMessages__c ?? UTIL_String.EMPTY);
		}
		return String.join(errorTexts, UTIL_String.LF).countMatches(buildHiddenValueNotSentText());
	}

	/**
	 * @description A handler a stored call can name, which counts the calls handed to it.
	 */
	public class CountingDelegate extends API_Outbound
	{
		/**
		 * @description Configures the handler with no triggering record requirement and a default mock body.
		 */
		public override void configure()
		{
			super.configure();
			requiresTriggeringRecord = false;
			defaultMockBody = RESPONSE_BODY;
		}

		/**
		 * @description Counts the call, then runs it as usual.
		 *
		 * @param apiCall The call handed to the handler.
		 */
		public override void process(ApiCall__c apiCall)
		{
			delegateProcessCount++;
			super.process(apiCall);
		}
	}

	/**
	 * @description A handler with its own service setting, as a handler in your org has one, so the dispatcher can run
	 * its saved call again. The setting allows five retries with a wait of 30 seconds, and logs issues when the running
	 * test says so (delegateSettingLogsIssues).
	 */
	public class DelegateWithItsOwnSetting extends API_Outbound
	{
		/**
		 * @description Sets the mock answer and the service setting.
		 */
		public override void configure()
		{
			super.configure();
			requiresTriggeringRecord = false;
			defaultMockBody = RESPONSE_BODY;

			ApiSetting__mdt handlerSetting = (ApiSetting__mdt)TST_Builder.of(ApiSetting__mdt.SObjectType)
					.withOverride(ApiSetting__mdt.IsActive__c, true)
					.withOverride(ApiSetting__mdt.ClassName__c, getServiceName())
					.withOverride(ApiSetting__mdt.DeveloperName, getServiceName())
					.withOverride(ApiSetting__mdt.MaxRetryCount__c, DELEGATE_RETRY_BUDGET)
					.withOverride(ApiSetting__mdt.RetryBackoffSeconds__c, RETRY_BACKOFF_SECONDS)
					.withOverride(ApiSetting__mdt.LogIssues__c, delegateSettingLogsIssues)
					.withoutInsertion()
					.build();
			applySettings(handlerSetting);
		}
	}

	/**
	 * @description Delegate handler that runs the standard outbound flow against its default mock body, so a call made
	 * through it reaches the circuit breaker check like any real handler's call.
	 */
	public class TestMockedHandler extends API_Outbound
	{
		/**
		 * @description Configure handler with no triggering record requirement and a default mock body.
		 */
		public override void configure()
		{
			super.configure();
			requiresTriggeringRecord = false;
			defaultMockBody = RESPONSE_BODY;
		}
	}

	/**
	 * @description DTO used for typed deserialization tests.
	 */
	private class ResponseDTO
	{
		/**
		 * @description The status field.
		 */
		public String status;

		/**
		 * @description The id field.
		 */
		public String id;
	}
}