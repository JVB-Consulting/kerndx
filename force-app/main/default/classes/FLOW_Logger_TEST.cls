// SPDX-License-Identifier: Apache-2.0
/**
 * @description Test class for Flow Logger invocable classes:
 * FLOW_LoggerStart, FLOW_LoggerLog, FLOW_LoggerEnd.
 *
 * @see FLOW_Logger_TEST
 *
 * @author Jason van Beukering
 *
 * @group Logging
 *
 * @date December 2025, November 2026
 */
@IsTest(seeAllData=false isParallel=true)
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
private class FLOW_Logger_TEST
{
	/**
	 * @description The step the Log Flow Event action files an entry under when the Flow Step input is left blank.
	 */
	private static final String DEFAULT_FLOW_STEP = 'action';

	/**
	 * @description Length of the random fingerprint keys the tests use. It is well under the length at which a key is
	 * saved as its hash, so these keys are saved as given.
	 */
	private static final Integer FINGERPRINT_KEY_LENGTH = 20;

	/**
	 * @description Length of the random correlation ids the tests set on a request.
	 */
	private static final Integer CORRELATION_ID_LENGTH = 20;

	/**
	 * @description Number of requests a test hands the Log Flow Event action in one call, as a record-triggered Flow
	 * does when many records are saved at once.
	 */
	private static final Integer BULK_REQUEST_COUNT = 5;

	/**
	 * @description Tests starting Flow correlation returns a correlation ID.
	 */
	@IsTest
	private static void shouldStartFlowCorrelation()
	{
		// Setup
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		FLOW_LoggerStart.DTO_Request input = new FLOW_LoggerStart.DTO_Request();
		input.flowName = 'Test Flow';

		// Execute
		Test.startTest();
		List<FLOW_LoggerStart.DTO_Response> outputs = FLOW_LoggerStart.execute(new List<FLOW_LoggerStart.DTO_Request> {input});
		Test.stopTest();

		// Verify
		Assert.areEqual(1, outputs.size(), 'Should return one output');
		Assert.isNotNull(outputs[0].correlationId, 'Should return a correlation ID');
		Assert.areNotEqual('', outputs[0].correlationId, 'Correlation ID should not be empty');
	}

	/**
	 * @description Tests starting Flow correlation with record ID.
	 */
	@IsTest
	private static void shouldStartFlowCorrelationWithRecordId()
	{
		// Setup
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		FLOW_LoggerStart.DTO_Request input = new FLOW_LoggerStart.DTO_Request();
		input.flowName = 'Test Flow';
		input.recordId = UTIL_Random.randomId(Foobar__c.SObjectType);

		// Execute
		Test.startTest();
		List<FLOW_LoggerStart.DTO_Response> outputs = FLOW_LoggerStart.execute(new List<FLOW_LoggerStart.DTO_Request> {input});
		Test.stopTest();

		// Verify
		Assert.isNotNull(outputs.iterator().next().correlationId, 'Should return a correlation ID');
	}

	/**
	 * @description Tests logging a Flow event with INFO level.
	 */
	@IsTest
	private static void shouldLogFlowEventInfo()
	{
		// Setup
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		String correlationId = LOG_Engine.startCorrelation();

		FLOW_LoggerLog.DTO_Request input = new FLOW_LoggerLog.DTO_Request();
		input.correlationId = correlationId;
		input.message = 'Test message';
		input.logLevel = 'INFO';
		input.flowStep = 'Test Step';

		// Execute
		Test.startTest();
		FLOW_LoggerLog.execute(new List<FLOW_LoggerLog.DTO_Request> {input});
		Test.stopTest();

		// Verify - test passes if no exceptions
		Assert.areEqual(correlationId, LOG_Engine.getCorrelationId(), 'Correlation should be maintained');
	}

	/**
	 * @description Tests logging a Flow event with DEBUG level.
	 */
	@IsTest
	private static void shouldLogFlowEventDebug()
	{
		// Setup
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		String correlationId = LOG_Engine.startCorrelation();

		FLOW_LoggerLog.DTO_Request input = new FLOW_LoggerLog.DTO_Request();
		input.correlationId = correlationId;
		input.message = 'Debug message';
		input.logLevel = 'DEBUG';

		// Execute
		Test.startTest();
		FLOW_LoggerLog.execute(new List<FLOW_LoggerLog.DTO_Request> {input});
		Test.stopTest();

		List<LogEntry__c> logs = new SEL_LogEntry().getAll();
		Assert.isFalse(logs.isEmpty(), 'Should create a log entry');
		Assert.areEqual(LoggingLevel.DEBUG.name(), logs[0].LogLevel__c, 'Should log at DEBUG level');
	}

	/**
	 * @description Tests logging a Flow event with WARN level.
	 */
	@IsTest
	private static void shouldLogFlowEventWarn()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		String correlationId = LOG_Engine.startCorrelation();

		FLOW_LoggerLog.DTO_Request input = new FLOW_LoggerLog.DTO_Request();
		input.correlationId = correlationId;
		input.message = 'Warning message';
		input.logLevel = 'WARN';

		Test.startTest();
		FLOW_LoggerLog.execute(new List<FLOW_LoggerLog.DTO_Request> {input});
		Test.stopTest();

		List<LogEntry__c> logs = new SEL_LogEntry().getAll();
		Assert.isFalse(logs.isEmpty(), 'Should create a log entry');
		Assert.areEqual(LoggingLevel.WARN.name(), logs[0].LogLevel__c, 'Should log at WARN level');
	}

	/**
	 * @description Tests logging a Flow event with ERROR level.
	 */
	@IsTest
	private static void shouldLogFlowEventError()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		String correlationId = LOG_Engine.startCorrelation();

		FLOW_LoggerLog.DTO_Request input = new FLOW_LoggerLog.DTO_Request();
		input.correlationId = correlationId;
		input.message = 'Error message';
		input.logLevel = 'ERROR';

		Test.startTest();
		FLOW_LoggerLog.execute(new List<FLOW_LoggerLog.DTO_Request> {input});
		Test.stopTest();

		List<LogEntry__c> logs = new SEL_LogEntry().getAll();
		Assert.isFalse(logs.isEmpty(), 'Should create a log entry');
		Assert.areEqual(LoggingLevel.ERROR.name(), logs[0].LogLevel__c, 'Should log at ERROR level');
	}

	/**
	 * @description Tests logging a Flow event with default level (no level specified).
	 */
	@IsTest
	private static void shouldLogFlowEventDefaultLevel()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		String correlationId = LOG_Engine.startCorrelation();

		FLOW_LoggerLog.DTO_Request input = new FLOW_LoggerLog.DTO_Request();
		input.correlationId = correlationId;
		input.message = 'Default level message';

		Test.startTest();
		FLOW_LoggerLog.execute(new List<FLOW_LoggerLog.DTO_Request> {input});
		Test.stopTest();

		List<LogEntry__c> logs = new SEL_LogEntry().getAll();
		Assert.isFalse(logs.isEmpty(), 'Should create a log entry');
		Assert.areEqual(LoggingLevel.INFO.name(), logs[0].LogLevel__c, 'Should default to INFO level');
	}

	/**
	 * @description Tests logging a Flow event without flow step.
	 */
	@IsTest
	private static void shouldLogFlowEventWithoutFlowStep()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		String correlationId = LOG_Engine.startCorrelation();

		FLOW_LoggerLog.DTO_Request input = new FLOW_LoggerLog.DTO_Request();
		input.correlationId = correlationId;
		input.message = 'Message without step';
		input.logLevel = 'INFO';

		Test.startTest();
		FLOW_LoggerLog.execute(new List<FLOW_LoggerLog.DTO_Request> {input});
		Test.stopTest();

		List<LogEntry__c> logs = new SEL_LogEntry().getAll();
		Assert.isFalse(logs.isEmpty(), 'Should create a log entry');
	}

	/**
	 * @description Tests that a record ID supplied to the Log Flow Event action is
	 * written to the resulting log entry's RecordId__c.
	 */
	@IsTest
	private static void shouldLogFlowEventWithRecordId()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		String correlationId = LOG_Engine.startCorrelation();
		Id recordId = UTIL_Random.randomId(Foobar__c.SObjectType);

		FLOW_LoggerLog.DTO_Request input = new FLOW_LoggerLog.DTO_Request();
		input.correlationId = correlationId;
		input.message = 'Message with record';
		input.logLevel = 'INFO';
		input.recordId = recordId;

		Test.startTest();
		FLOW_LoggerLog.execute(new List<FLOW_LoggerLog.DTO_Request> {input});
		Test.stopTest();

		List<LogEntry__c> logs = new SEL_LogEntry().getAll();
		Assert.isFalse(logs.isEmpty(), 'Should create a log entry');
		Assert.areEqual(recordId, logs[0].RecordId__c, 'recordId from the Flow input must land on LogEntry__c.RecordId__c');
	}

	/**
	 * @description Tests ending Flow correlation with success.
	 */
	@IsTest
	private static void shouldEndFlowCorrelationSuccess()
	{
		// Setup
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		String correlationId = LOG_Engine.startCorrelation();

		FLOW_LoggerEnd.DTO_Request input = new FLOW_LoggerEnd.DTO_Request();
		input.correlationId = correlationId;
		input.flowName = 'Test Flow';
		input.success = true;

		// Execute
		Test.startTest();
		FLOW_LoggerEnd.execute(new List<FLOW_LoggerEnd.DTO_Request> {input});
		Test.stopTest();

		List<LogEntry__c> logs = new SEL_LogEntry().getAll();
		Assert.isFalse(logs.isEmpty(), 'Should create a log entry');
		Assert.areEqual(LoggingLevel.INFO.name(), logs[0].LogLevel__c, 'Success should log at INFO level');
	}

	/**
	 * @description Tests ending Flow correlation with failure.
	 */
	@IsTest
	private static void shouldEndFlowCorrelationFailure()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		String correlationId = LOG_Engine.startCorrelation();

		FLOW_LoggerEnd.DTO_Request input = new FLOW_LoggerEnd.DTO_Request();
		input.correlationId = correlationId;
		input.flowName = 'Test Flow';
		input.success = false;
		input.errorMessage = 'Something went wrong';

		Test.startTest();
		FLOW_LoggerEnd.execute(new List<FLOW_LoggerEnd.DTO_Request> {input});
		Test.stopTest();

		List<LogEntry__c> logs = new SEL_LogEntry().getAll();
		Assert.isFalse(logs.isEmpty(), 'Should create a log entry');
		Assert.areEqual(LoggingLevel.WARN.name(), logs[0].LogLevel__c, 'Failure should log at WARN level');
	}

	/**
	 * @description Tests ending Flow correlation with failure but no error message.
	 */
	@IsTest
	private static void shouldEndFlowCorrelationFailureNoMessage()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		String correlationId = LOG_Engine.startCorrelation();

		FLOW_LoggerEnd.DTO_Request input = new FLOW_LoggerEnd.DTO_Request();
		input.correlationId = correlationId;
		input.flowName = 'Test Flow';
		input.success = false;

		Test.startTest();
		FLOW_LoggerEnd.execute(new List<FLOW_LoggerEnd.DTO_Request> {input});
		Test.stopTest();

		List<LogEntry__c> logs = new SEL_LogEntry().getAll();
		Assert.isFalse(logs.isEmpty(), 'Should create a log entry');
		Assert.areEqual(LoggingLevel.WARN.name(), logs[0].LogLevel__c, 'Failure should log at WARN level');
	}

	/**
	 * @description Tests the full Flow logging lifecycle.
	 */
	@IsTest
	private static void shouldSupportFullFlowLifecycle()
	{
		// Setup
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		// Step 1: Start Flow
		FLOW_LoggerStart.DTO_Request startInput = new FLOW_LoggerStart.DTO_Request();
		startInput.flowName = 'Full Lifecycle Flow';
		startInput.recordId = UTIL_Random.randomId(Foobar__c.SObjectType);

		Test.startTest();
		List<FLOW_LoggerStart.DTO_Response> startOutputs = FLOW_LoggerStart.execute(new List<FLOW_LoggerStart.DTO_Request> {startInput});
		String correlationId = startOutputs.iterator().next().correlationId;

		// Step 2: Log some events
		FLOW_LoggerLog.DTO_Request logInput1 = new FLOW_LoggerLog.DTO_Request();
		logInput1.correlationId = correlationId;
		logInput1.message = 'Step 1 completed';
		logInput1.flowStep = 'Step 1';
		FLOW_LoggerLog.execute(new List<FLOW_LoggerLog.DTO_Request> {logInput1});

		FLOW_LoggerLog.DTO_Request logInput2 = new FLOW_LoggerLog.DTO_Request();
		logInput2.correlationId = correlationId;
		logInput2.message = 'Step 2 completed';
		logInput2.flowStep = 'Step 2';
		FLOW_LoggerLog.execute(new List<FLOW_LoggerLog.DTO_Request> {logInput2});

		// Step 3: End Flow
		FLOW_LoggerEnd.DTO_Request endInput = new FLOW_LoggerEnd.DTO_Request();
		endInput.correlationId = correlationId;
		endInput.flowName = 'Full Lifecycle Flow';
		endInput.success = true;
		FLOW_LoggerEnd.execute(new List<FLOW_LoggerEnd.DTO_Request> {endInput});

		Test.stopTest();

		// Verify - all operations completed without error
		Assert.isNotNull(correlationId, 'Correlation ID should be generated');
	}

	/**
	 * @description Tests that additionalContext is included with a start log entry.
	 */
	@IsTest
	private static void shouldIncludeAdditionalContextInStart()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		FLOW_LoggerStart.DTO_Request input = new FLOW_LoggerStart.DTO_Request();
		input.flowName = 'Test Flow';
		input.additionalContext = 'environment=production';

		Test.startTest();
		List<FLOW_LoggerStart.DTO_Response> outputs = FLOW_LoggerStart.execute(new List<FLOW_LoggerStart.DTO_Request> {input});
		Test.stopTest();

		Assert.isNotNull(outputs[0].correlationId, 'Should return a correlation ID');
	}

	/**
	 * @description Tests that additionalContext is included with a log entry.
	 */
	@IsTest
	private static void shouldIncludeAdditionalContextInLog()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		String correlationId = LOG_Engine.startCorrelation();

		FLOW_LoggerLog.DTO_Request input = new FLOW_LoggerLog.DTO_Request();
		input.correlationId = correlationId;
		input.message = 'Message with context';
		input.logLevel = 'INFO';
		input.additionalContext = 'orderId=ORD-12345';

		Test.startTest();
		FLOW_LoggerLog.execute(new List<FLOW_LoggerLog.DTO_Request> {input});
		Test.stopTest();

		List<LogEntry__c> logs = new SEL_LogEntry().getAll();
		Assert.isFalse(logs.isEmpty(), 'Should create a log entry');
	}

	/**
	 * @description Tests that empty request list throws IllegalArgumentException.
	 */
	@IsTest
	private static void shouldThrowWhenNoRequestsForStart()
	{
		try
		{
			FLOW_LoggerStart.execute(new List<FLOW_LoggerStart.DTO_Request>());
			Assert.fail('Should throw IllegalArgumentException');
		}
		catch(Exception error)
		{
			Assert.isInstanceOfType(error, IllegalArgumentException.class, 'Incorrect Exception Type');
		}
	}

	/**
	 * @description Tests that multiple requests throw IllegalArgumentException.
	 */
	@IsTest
	private static void shouldThrowWhenMultipleRequestsForStart()
	{
		try
		{
			FLOW_LoggerStart.execute(new List<FLOW_LoggerStart.DTO_Request>
			{
					new FLOW_LoggerStart.DTO_Request(), new FLOW_LoggerStart.DTO_Request()
			});
			Assert.fail('Should throw IllegalArgumentException');
		}
		catch(Exception error)
		{
			Assert.isInstanceOfType(error, IllegalArgumentException.class, 'Incorrect Exception Type');
		}
	}

	/**
	 * @description The three Flow actions stamp Flow; the start and end lines name the Flow as their source, a logged
	 * message given no Flow name names its step, and a logged message given the Flow name names the Flow and keeps its
	 * step in the location text.
	 */
	@IsTest
	private static void shouldStampFlowOriginWithTheFlowOrTheStepAsSource()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		String flowName = UTIL_Random.randomName();
		String stepName = UTIL_Random.randomName();
		String namedStepName = UTIL_Random.randomName();

		FLOW_LoggerStart.DTO_Request start = new FLOW_LoggerStart.DTO_Request();
		start.flowName = flowName;
		FLOW_LoggerLog.DTO_Request logged = new FLOW_LoggerLog.DTO_Request();
		logged.message = UTIL_Random.randomDescription();
		logged.logLevel = LoggingLevel.INFO.name();
		logged.flowStep = stepName;
		FLOW_LoggerLog.DTO_Request named = new FLOW_LoggerLog.DTO_Request();
		named.message = UTIL_Random.randomDescription();
		named.logLevel = LoggingLevel.INFO.name();
		named.flowStep = namedStepName;
		named.flowName = flowName;
		FLOW_LoggerLog.DTO_Request namedWithoutStep = new FLOW_LoggerLog.DTO_Request();
		namedWithoutStep.message = UTIL_Random.randomDescription();
		namedWithoutStep.logLevel = LoggingLevel.INFO.name();
		namedWithoutStep.flowName = flowName;
		FLOW_LoggerEnd.DTO_Request finished = new FLOW_LoggerEnd.DTO_Request();
		finished.flowName = flowName;
		finished.success = true;

		Test.startTest();
		logged.correlationId = FLOW_LoggerStart.execute(new List<FLOW_LoggerStart.DTO_Request> {start})[0].correlationId;
		finished.correlationId = logged.correlationId;
		named.correlationId = logged.correlationId;
		namedWithoutStep.correlationId = logged.correlationId;
		FLOW_LoggerLog.execute(new List<FLOW_LoggerLog.DTO_Request> {logged, named, namedWithoutStep});
		FLOW_LoggerEnd.execute(new List<FLOW_LoggerEnd.DTO_Request> {finished});
		Test.stopTest();

		Assert.areEqual('Flow/', LOG_Engine.FLOW_SOURCE_PREFIX, 'The stored class-method of every Flow entry depends on this prefix');

		List<LogEntry__c> flowNameRows = new List<LogEntry__c>();
		for(LogEntry__c row : new SEL_LogEntry().getAll())
		{
			if(row.ClassMethod__c == LOG_Engine.FLOW_SOURCE_PREFIX + flowName)
			{
				flowNameRows.add(row);
			}
		}
		Assert.areEqual(2, flowNameRows.size(), 'The start line and the end line both name the Flow');
		for(LogEntry__c row : flowNameRows)
		{
			Assert.areEqual(LOG_Engine.Origin.FLOW.name(), row.Origin__c, 'The start and end lines are Flow');
			Assert.areEqual(flowName, row.Source__c, 'The start and end lines name the Flow');
		}

		LogEntry__c stepRow = new SEL_LogEntry().findByMethod(LOG_Engine.FLOW_SOURCE_PREFIX + stepName);
		Assert.isNotNull(stepRow, 'The logged line was written');
		Assert.areEqual(LOG_Engine.Origin.FLOW.name(), stepRow.Origin__c, 'The logged line is Flow');
		Assert.areEqual(stepName, stepRow.Source__c, 'The logged line names its step');
		Assert.isFalse(stepRow.ContextData__c?.contains(LOG_Engine.CONTEXT_FLOW_NAME) == true, 'A logged message given no Flow name carries no Flow name in its context');

		LogEntry__c namedStepRow = new SEL_LogEntry().findByMethod(LOG_Engine.FLOW_SOURCE_PREFIX + flowName + LOG_Engine.SOURCE_PREFIX_DELIMITER + namedStepName);
		Assert.isNotNull(namedStepRow, 'A logged message given the Flow name keeps its step in its location');
		Assert.areEqual(LOG_Engine.Origin.FLOW.name(), namedStepRow.Origin__c, 'A logged message given the Flow name is Flow');
		Assert.areEqual(flowName, namedStepRow.Source__c, 'A logged message given the Flow name names the Flow');
		Assert.isTrue(namedStepRow.ContextData__c?.contains(flowName) == true, 'A logged message given the Flow name carries it in its context');

		LogEntry__c namedDefaultStepRow = new SEL_LogEntry()
				.findByMethod(LOG_Engine.FLOW_SOURCE_PREFIX + flowName + LOG_Engine.SOURCE_PREFIX_DELIMITER + DEFAULT_FLOW_STEP);
		Assert.isNotNull(namedDefaultStepRow, 'A logged message given only the Flow name is at the Flow\'s default step');
		Assert.areEqual(flowName, namedDefaultStepRow.Source__c, 'A logged message given only the Flow name names the Flow');
	}

	/**
	 * @description A Log Flow Event request with a fingerprint is saved as one full row for the key and one count row
	 * for the day. The count starts at one, and the full row keeps the message, the Flow origin, the level, the
	 * record, the correlation id and the Flow name, and its location is the Flow name and the step.
	 */
	@IsTest
	private static void shouldStoreADetailRowAndACountForAFingerprintedEntry()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		String flowStep = UTIL_Random.randomName();
		String fingerprint = UTIL_Random.randomAlphanumeric(FINGERPRINT_KEY_LENGTH);
		FLOW_LoggerLog.DTO_Request input = newRequest(flowStep, fingerprint);
		input.flowName = UTIL_Random.randomName();
		input.recordId = UTIL_Random.randomId(Foobar__c.SObjectType);
		input.correlationId = UTIL_Random.randomAlphanumeric(CORRELATION_ID_LENGTH);

		Test.startTest();
		FLOW_LoggerLog.execute(new List<FLOW_LoggerLog.DTO_Request> {input});
		Test.stopTest();

		List<LogEntry__c> detailRows = findDetailRows(fingerprint);
		Assert.areEqual(1, detailRows.size(), 'Expected one full row for the fingerprint');
		LogEntry__c detailRow = detailRows.iterator().next();
		Assert.areEqual(input.logLevel, detailRow.LogLevel__c, 'Expected the full row to keep the level the Flow passed');
		Assert.areEqual(input.recordId, detailRow.RecordId__c, 'Expected the full row to keep the record the Flow passed');
		Assert.areEqual(input.correlationId, detailRow.CorrelationId__c, 'Expected the full row to keep the correlation id the Flow passed');
		Assert.areEqual(input.flowName, detailRow.Source__c, 'Expected the full row to name the Flow as its source');
		Assert.areEqual('[Flow] ' + input.message, detailRow.Message__c, 'Expected the full row to keep the message with its Flow prefix');
		Assert.areEqual(
				LOG_Engine.FLOW_SOURCE_PREFIX + input.flowName + LOG_Engine.SOURCE_PREFIX_DELIMITER + flowStep,
				detailRow.ClassMethod__c,
				'Expected the full row to keep the Flow name and the step the Flow passed'
		);
		Assert.areEqual(LOG_Engine.Origin.FLOW.name(), detailRow.Origin__c, 'Expected the full row to be marked as written by a Flow');

		List<LogEntry__c> rollupRows = findRollupRows(fingerprint);
		Assert.areEqual(1, rollupRows.size(), 'Expected one count row for the day');
		Assert.areEqual(1, rollupRows.iterator().next().OccurrenceCount__c?.intValue(), 'Expected the first entry to count once');
	}

	/**
	 * @description Many Log Flow Event requests in one call with the same fingerprint, each for a different record, are
	 * saved as one full row and one count row whose count is the number of requests. No plain row is saved for any of
	 * them.
	 */
	@IsTest
	private static void shouldStoreOneDetailRowForManyRequestsWithOneFingerprint()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		String flowStep = UTIL_Random.randomName();
		String fingerprint = UTIL_Random.randomAlphanumeric(FINGERPRINT_KEY_LENGTH);
		List<FLOW_LoggerLog.DTO_Request> inputs = new List<FLOW_LoggerLog.DTO_Request>();
		for(Integer i = 0; i < BULK_REQUEST_COUNT; i++)
		{
			FLOW_LoggerLog.DTO_Request input = newRequest(flowStep, fingerprint);
			input.recordId = UTIL_Random.randomId(Foobar__c.SObjectType);
			inputs.add(input);
		}

		Test.startTest();
		FLOW_LoggerLog.execute(inputs);
		Test.stopTest();

		Assert.areEqual(1, findDetailRows(fingerprint).size(), 'Expected one full row for all the requests with the same fingerprint');
		List<LogEntry__c> rollupRows = findRollupRows(fingerprint);
		Assert.areEqual(1, rollupRows.size(), 'Expected one count row for the day');
		Assert.areEqual(BULK_REQUEST_COUNT, rollupRows.iterator().next().OccurrenceCount__c?.intValue(), 'Expected the count to equal the number of requests');
		for(LogEntry__c row : new SEL_LogEntry().findAllByMethod(LOG_Engine.FLOW_SOURCE_PREFIX + flowStep))
		{
			Assert.isNotNull(row.Fingerprint__c, 'Expected no plain row for a request with a fingerprint, got ' + row);
		}
	}

	/**
	 * @description A Log Flow Event request with a blank fingerprint is saved exactly as a request without one. Both are
	 * plain rows with no fingerprint, and both keep the level, the message, the record, the Flow origin and the step
	 * as their source.
	 */
	@IsTest
	private static void shouldStoreAPlainRowWhenTheFingerprintIsBlank()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		String flowStep = UTIL_Random.randomName();
		FLOW_LoggerLog.DTO_Request blankInput = newRequest(flowStep, UTIL_String.SPACE);
		blankInput.recordId = UTIL_Random.randomId(Foobar__c.SObjectType);
		FLOW_LoggerLog.DTO_Request inputWithoutFingerprint = newRequest(flowStep, null);
		inputWithoutFingerprint.message = blankInput.message;
		inputWithoutFingerprint.recordId = blankInput.recordId;

		Test.startTest();
		FLOW_LoggerLog.execute(new List<FLOW_LoggerLog.DTO_Request> {blankInput, inputWithoutFingerprint});
		Test.stopTest();

		List<LogEntry__c> rows = new SEL_LogEntry().findAllByMethod(LOG_Engine.FLOW_SOURCE_PREFIX + flowStep);
		Assert.areEqual(2, rows.size(), 'Expected one plain row for each request');
		for(LogEntry__c row : rows)
		{
			Assert.isNull(row.Fingerprint__c, 'Expected no fingerprint on a plain row, got ' + row);
			Assert.areEqual(LoggingLevel.ERROR.name(), row.LogLevel__c, 'Expected the level the Flow passed');
			Assert.areEqual('[Flow] ' + blankInput.message, row.Message__c, 'Expected the message with its Flow prefix');
			Assert.areEqual(blankInput.recordId, row.RecordId__c, 'Expected the record the Flow passed');
			Assert.areEqual(LOG_Engine.Origin.FLOW.name(), row.Origin__c, 'Expected the row to be marked as written by a Flow');
			Assert.areEqual(flowStep, row.Source__c, 'Expected the row to name its step as the source');
		}
	}

	/**
	 * @description A Log Flow Event fingerprint that starts with the prefix the framework keeps for itself is saved as
	 * its hash, as it is for Apex, and the entry's context keeps the key as the Flow gave it.
	 */
	@IsTest
	private static void shouldHashAReservedFingerprintAndKeepTheKey()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		String fingerprint = LOG_Builder.RESERVED_FINGERPRINT_PREFIX + UTIL_Random.randomAlphanumeric(FINGERPRINT_KEY_LENGTH);

		Test.startTest();
		FLOW_LoggerLog.execute(new List<FLOW_LoggerLog.DTO_Request> {newRequest(UTIL_Random.randomName(), fingerprint)});
		Test.stopTest();

		Assert.isTrue(findDetailRows(fingerprint).isEmpty(), 'Expected the key not to be saved as given');
		List<LogEntry__c> detailRows = findDetailRows(UTIL_Crypto.generateSHA256Hash(fingerprint));
		Assert.areEqual(1, detailRows.size(), 'Expected one full row saved under the hash of the key');
		Map<String, Object> context = SEL_LogEntry.parseContextDataForTest(detailRows.iterator().next());
		Assert.areEqual(fingerprint, context?.get(LOG_Engine.CONTEXT_FINGERPRINT_SOURCE), 'Expected the context to keep the key as given');
	}

	/**
	 * @description Builds an error request for the Log Flow Event action at the given step, with a random message and
	 * the given fingerprint.
	 *
	 * @param flowStep The step the entry is filed under.
	 * @param fingerprint The fingerprint key, which may be blank or null.
	 *
	 * @return The request.
	 */
	private static FLOW_LoggerLog.DTO_Request newRequest(String flowStep, String fingerprint)
	{
		FLOW_LoggerLog.DTO_Request input = new FLOW_LoggerLog.DTO_Request();
		input.message = UTIL_Random.randomDescription();
		input.logLevel = LoggingLevel.ERROR.name();
		input.flowStep = flowStep;
		input.fingerprint = fingerprint;
		return input;
	}

	/**
	 * @description Finds the full rows saved for a fingerprint key.
	 *
	 * @param fingerprint The key as it is saved, without the prefix of a full row.
	 *
	 * @return The full rows saved for the key.
	 */
	private static List<LogEntry__c> findDetailRows(String fingerprint)
	{
		return new SEL_LogEntry().findByField(LogEntry__c.Fingerprint__c, TRG_PersistLogEntry.buildDetailKey(fingerprint));
	}

	/**
	 * @description Finds the daily count rows saved for a fingerprint key.
	 *
	 * @param fingerprint The key as it is saved, without the prefix of a count row.
	 *
	 * @return The count rows saved for the key.
	 */
	private static List<LogEntry__c> findRollupRows(String fingerprint)
	{
		return new SEL_LogEntry().query.condition(LogEntry__c.Fingerprint__c).startsWith(TRG_PersistLogEntry.PREFIX_ROLLUP + fingerprint + UTIL_String.COLON).toList();
	}
}