// SPDX-License-Identifier: Apache-2.0
/**
 * @description Tests the behaviour of the associated invocable class
 *
 * @see FLOW_WriteLog
 *
 * @author Jason van Beukering
 *
 * @group Logging
 *
 * @date September 2025, November 2026
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest(seeAllData=false isParallel=true)
private class FLOW_WriteLog_TEST
{
	/**
	 * @description Key of the map the logger wraps its merged context in when it serialises `ContextData__c`.
	 */
	private static final String CONTEXT_DATA_KEY = 'contextData';

	/**
	 * @description Length of the random fingerprint keys the tests use. It is well under the length at which a key is
	 * saved as its hash, so these keys are saved as given.
	 */
	private static final Integer FINGERPRINT_KEY_LENGTH = 20;

	/**
	 * @description Number of requests a test hands the action in one call, as a record-triggered Flow does when many
	 * records are saved at once.
	 */
	private static final Integer BULK_REQUEST_COUNT = 5;

	/**
	 * @description The fields that must be the same on a row written with a blank fingerprint and on a row written
	 * without one.
	 */
	private static final List<SObjectField> PLAIN_ROW_FIELDS = new List<SObjectField>
	{
			LogEntry__c.ClassMethod__c,
			LogEntry__c.CorrelationId__c,
			LogEntry__c.Fingerprint__c,
			LogEntry__c.LogLevel__c,
			LogEntry__c.Message__c,
			LogEntry__c.OccurrenceCount__c,
			LogEntry__c.Origin__c,
			LogEntry__c.RecordId__c,
			LogEntry__c.ShortMessage__c,
			LogEntry__c.Source__c
	};

	/**
	 * @description Checks to see the messages are logged as expected
	 *
	 * @see FLOW_WriteLog.writeLog
	 */
	@IsTest
	private static void writeLog()
	{
		final Id recordId = UTIL_Random.randomId(Foobar__c.SObjectType);
		final String classMethod = FLOW_WriteLog_TEST.class.getName() + '.writeLog';
		final String message = UTIL_Random.randomDescription();
		final String shortMessage = UTIL_Random.randomName();

		List<FLOW_WriteLog.DTO_Request> dtoRequests = new List<FLOW_WriteLog.DTO_Request>();

		for(Integer i = 0; i < 3; i++)
		{
			FLOW_WriteLog.DTO_Request dtoRequest = new FLOW_WriteLog.DTO_Request();

			dtoRequest.classMethod = classMethod;
			dtoRequest.logLevel = 'INVALID'; //Tests that it converts invalid logLevel to "INFO"
			dtoRequest.message = message;
			dtoRequest.recordId = recordId;
			dtoRequest.shortMessage = shortMessage;

			dtoRequests.add(dtoRequest);
		}

		LOG_Builder.ignoreTestMode = true;

		Test.startTest();

		FLOW_WriteLog.writeLog(dtoRequests);

		Test.stopTest();

		List<LogEntry__c> foundLogs = new SEL_LogEntry().findAllByMethod(classMethod);
		Assert.areEqual(dtoRequests.size(), foundLogs.size(), 'Incorrect number of logs written');

		LogEntry__c foundLog = foundLogs.iterator().next();

		Assert.areEqual(LoggingLevel.INFO.name(), foundLog.LogLevel__c, 'Invalid Log Value');
		Assert.areEqual(classMethod, foundLog.ClassMethod__c, 'Invalid Log Value');
		Assert.areEqual('[Flow] ' + message, foundLog.Message__c, 'The message should carry the Flow provenance prefix');
		Assert.areEqual(recordId, foundLog.RecordId__c, 'Invalid Log Value');
		Assert.areEqual(shortMessage, foundLog.ShortMessage__c, 'Invalid Log Value');
	}

	/**
	 * @description Tests that correlation ID is set when provided from Flow.
	 *
	 * @see FLOW_WriteLog.writeLog
	 */
	@IsTest
	private static void writeLogSetsCorrelationId()
	{
		final String correlationId = 'flow-correlation-' + System.currentTimeMillis();
		final String classMethod = FLOW_WriteLog_TEST.class.getName() + '.writeLogSetsCorrelationId';

		FLOW_WriteLog.DTO_Request dtoRequest = new FLOW_WriteLog.DTO_Request();
		dtoRequest.classMethod = classMethod;
		dtoRequest.correlationId = correlationId;
		dtoRequest.logLevel = 'INFO';
		dtoRequest.message = 'Test message with correlation';

		LOG_Builder.ignoreTestMode = true;

		Test.startTest();

		FLOW_WriteLog.writeLog(new List<FLOW_WriteLog.DTO_Request> {dtoRequest});

		Test.stopTest();

		Assert.areEqual(correlationId, LOG_Builder.correlationId, 'Correlation ID should be set from Flow');
	}

	/**
	 * @description Tests that blank correlation ID does not affect logging.
	 *
	 * @see FLOW_WriteLog.writeLog
	 */
	@IsTest
	private static void writeLogHandlesBlankCorrelationId()
	{
		final String classMethod = FLOW_WriteLog_TEST.class.getName() + '.writeLogHandlesBlankCorrelationId';

		// Clear any existing correlation
		LOG_Engine.currentCorrelationId = null;

		FLOW_WriteLog.DTO_Request dtoRequest = new FLOW_WriteLog.DTO_Request();
		dtoRequest.classMethod = classMethod;
		dtoRequest.correlationId = null; // Explicitly null
		dtoRequest.logLevel = 'INFO';
		dtoRequest.message = 'Test message without correlation';

		LOG_Builder.ignoreTestMode = true;

		Test.startTest();

		FLOW_WriteLog.writeLog(new List<FLOW_WriteLog.DTO_Request> {dtoRequest});

		Test.stopTest();

		Assert.isNull(LOG_Builder.correlationId, 'Correlation ID should remain null when not provided');
	}

	/**
	 * @description Tests that ERROR log level is correctly applied.
	 *
	 * @see FLOW_WriteLog.writeLog
	 */
	@IsTest
	private static void writeLogWithErrorLevel()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		final String classMethod = FLOW_WriteLog_TEST.class.getName() + '.writeLogWithErrorLevel';
		final String message = UTIL_Random.randomDescription();

		FLOW_WriteLog.DTO_Request dtoRequest = new FLOW_WriteLog.DTO_Request();
		dtoRequest.classMethod = classMethod;
		dtoRequest.logLevel = 'ERROR';
		dtoRequest.message = message;

		Test.startTest();

		FLOW_WriteLog.writeLog(new List<FLOW_WriteLog.DTO_Request> {dtoRequest});

		Test.stopTest();

		List<LogEntry__c> foundLogs = new SEL_LogEntry().findAllByMethod(classMethod);
		Assert.areEqual(1, foundLogs.size(), 'Should have one log entry');
		Assert.areEqual(LoggingLevel.ERROR.name(), foundLogs[0].LogLevel__c, 'Log level should be ERROR');
	}

	/**
	 * @description Tests that DEBUG log level is correctly applied.
	 *
	 * @see FLOW_WriteLog.writeLog
	 */
	@IsTest
	private static void writeLogWithDebugLevel()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		final String classMethod = FLOW_WriteLog_TEST.class.getName() + '.writeLogWithDebugLevel';
		final String message = UTIL_Random.randomDescription();

		FLOW_WriteLog.DTO_Request dtoRequest = new FLOW_WriteLog.DTO_Request();
		dtoRequest.classMethod = classMethod;
		dtoRequest.logLevel = 'DEBUG';
		dtoRequest.message = message;

		Test.startTest();

		FLOW_WriteLog.writeLog(new List<FLOW_WriteLog.DTO_Request> {dtoRequest});

		Test.stopTest();

		List<LogEntry__c> foundLogs = new SEL_LogEntry().findAllByMethod(classMethod);
		Assert.areEqual(1, foundLogs.size(), 'Should have one log entry');
		Assert.areEqual(LoggingLevel.DEBUG.name(), foundLogs[0].LogLevel__c, 'Log level should be DEBUG');
	}

	/**
	 * @description Tests that WARN log level is correctly applied.
	 *
	 * @see FLOW_WriteLog.writeLog
	 */
	@IsTest
	private static void writeLogWithWarnLevel()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		final String classMethod = FLOW_WriteLog_TEST.class.getName() + '.writeLogWithWarnLevel';
		final String message = UTIL_Random.randomDescription();

		FLOW_WriteLog.DTO_Request dtoRequest = new FLOW_WriteLog.DTO_Request();
		dtoRequest.classMethod = classMethod;
		dtoRequest.logLevel = 'WARN';
		dtoRequest.message = message;

		Test.startTest();

		FLOW_WriteLog.writeLog(new List<FLOW_WriteLog.DTO_Request> {dtoRequest});

		Test.stopTest();

		List<LogEntry__c> foundLogs = new SEL_LogEntry().findAllByMethod(classMethod);
		Assert.areEqual(1, foundLogs.size(), 'Should have one log entry');
		Assert.areEqual(LoggingLevel.WARN.name(), foundLogs[0].LogLevel__c, 'Log level should be WARN');
	}

	/**
	 * @description A line written by the Flow action is stamped Flow, names the class the Flow passed as its
	 * source, and leaves the context stack as it found it.
	 *
	 * @see FLOW_WriteLog.writeLog
	 */
	@IsTest
	private static void writeLogStampsFlowOriginAndKeepsTheStackBalanced()
	{
		final String classMethod = FLOW_WriteLog_TEST.class.getName() + '.stamped';
		FLOW_WriteLog.DTO_Request dtoRequest = new FLOW_WriteLog.DTO_Request();
		dtoRequest.classMethod = classMethod;
		dtoRequest.message = UTIL_Random.randomDescription();
		LOG_Builder.ignoreTestMode = true;
		Integer depthBefore = LOG_Engine.getContextStackDepth();

		Test.startTest();
		FLOW_WriteLog.writeLog(new List<FLOW_WriteLog.DTO_Request> {dtoRequest});
		Test.stopTest();

		Assert.areEqual(depthBefore, LOG_Engine.getContextStackDepth(), 'The action pops the context it pushed');
		LogEntry__c foundLog = new SEL_LogEntry().findByMethod(classMethod);
		Assert.isNotNull(foundLog, 'The line was written');
		Assert.areEqual(LOG_Engine.Origin.FLOW.name(), foundLog.Origin__c, 'A Flow wrote this line');
		String expectedSource = classMethod.removeStart(UTIL_System.getManagedPackageNamespacePrefix(UTIL_String.DOT)).substringBefore(UTIL_String.DOT);
		Assert.areEqual(expectedSource, foundLog.Source__c, 'The source is the class the Flow passed');
		Map<String, Object> envelope = (Map<String, Object>)JSON.deserializeUntyped(foundLog.ContextData__c);
		Map<String, Object> contextData = (Map<String, Object>)envelope.get(CONTEXT_DATA_KEY);
		Assert.areEqual(LOG_Engine.FLOW_SOURCE_MARKER, contextData.get(LOG_Engine.CONTEXT_SOURCE),
				'The context carries the Flow marker its sibling action writes');
	}

	/**
	 * @description A request that names no class and method is written under the action's own default label, whose
	 * slash and method text every value already stored on an entry depends on.
	 *
	 * @see FLOW_WriteLog.writeLog
	 */
	@IsTest
	private static void writeLogLabelsABlankClassMethodWithTheActionsDefault()
	{
		final String expectedClassMethod = FLOW_WriteLog.class.getName() + '/writeLog';
		FLOW_WriteLog.DTO_Request dtoRequest = new FLOW_WriteLog.DTO_Request();
		dtoRequest.message = UTIL_Random.randomDescription();
		LOG_Builder.ignoreTestMode = true;

		Test.startTest();
		FLOW_WriteLog.writeLog(new List<FLOW_WriteLog.DTO_Request> {dtoRequest});
		Test.stopTest();

		LogEntry__c foundLog = new SEL_LogEntry().findByMethod(expectedClassMethod);
		Assert.isNotNull(foundLog, 'The line was written under the action\'s default label, with the slash and the method text every stored value depends on');
	}

	/**
	 * @description A request with a fingerprint is saved as one full row for the key and one count row for the day.
	 * The count starts at one, and the full row keeps the message, the location, the Flow origin, the level, the
	 * record and the summary.
	 *
	 * @see FLOW_WriteLog.writeLog
	 */
	@IsTest
	private static void shouldStoreADetailRowAndACountForAFingerprintedEntry()
	{
		final String classMethod = FLOW_WriteLog_TEST.class.getName() + '.fingerprinted';
		final String fingerprint = UTIL_Random.randomAlphanumeric(FINGERPRINT_KEY_LENGTH);
		FLOW_WriteLog.DTO_Request dtoRequest = newRequest(classMethod, fingerprint);
		dtoRequest.recordId = UTIL_Random.randomId(Foobar__c.SObjectType);
		dtoRequest.shortMessage = UTIL_Random.randomName();
		LOG_Builder.ignoreTestMode = true;

		Test.startTest();
		FLOW_WriteLog.writeLog(new List<FLOW_WriteLog.DTO_Request> {dtoRequest});
		Test.stopTest();

		List<LogEntry__c> detailRows = findDetailRows(fingerprint);
		Assert.areEqual(1, detailRows.size(), 'Expected one full row for the fingerprint');
		LogEntry__c detailRow = detailRows.iterator().next();
		Assert.areEqual(dtoRequest.logLevel, detailRow.LogLevel__c, 'Expected the full row to keep the level the Flow passed');
		Assert.areEqual(dtoRequest.recordId, detailRow.RecordId__c, 'Expected the full row to keep the record the Flow passed');
		Assert.areEqual(dtoRequest.shortMessage, detailRow.ShortMessage__c, 'Expected the full row to keep the summary the Flow passed');
		Assert.areEqual('[Flow] ' + dtoRequest.message, detailRow.Message__c, 'Expected the full row to keep the message with its Flow prefix');
		Assert.areEqual(classMethod, detailRow.ClassMethod__c, 'Expected the full row to keep the location the Flow passed');
		Assert.areEqual(LOG_Engine.Origin.FLOW.name(), detailRow.Origin__c, 'Expected the full row to be marked as written by a Flow');

		List<LogEntry__c> rollupRows = findRollupRows(fingerprint);
		Assert.areEqual(1, rollupRows.size(), 'Expected one count row for the day');
		Assert.areEqual(1, rollupRows.iterator().next().OccurrenceCount__c?.intValue(), 'Expected the first entry to count once');
	}

	/**
	 * @description Many requests in one call with the same fingerprint, each for a different record, are saved as one
	 * full row and one count row whose count is the number of requests. No plain row is saved for any of them.
	 *
	 * @see FLOW_WriteLog.writeLog
	 */
	@IsTest
	private static void shouldStoreOneDetailRowForManyRequestsWithOneFingerprint()
	{
		final String classMethod = FLOW_WriteLog_TEST.class.getName() + '.manyRequests';
		final String fingerprint = UTIL_Random.randomAlphanumeric(FINGERPRINT_KEY_LENGTH);
		List<FLOW_WriteLog.DTO_Request> dtoRequests = new List<FLOW_WriteLog.DTO_Request>();
		for(Integer i = 0; i < BULK_REQUEST_COUNT; i++)
		{
			FLOW_WriteLog.DTO_Request dtoRequest = newRequest(classMethod, fingerprint);
			dtoRequest.recordId = UTIL_Random.randomId(Foobar__c.SObjectType);
			dtoRequests.add(dtoRequest);
		}
		LOG_Builder.ignoreTestMode = true;

		Test.startTest();
		FLOW_WriteLog.writeLog(dtoRequests);
		Test.stopTest();

		Assert.areEqual(1, findDetailRows(fingerprint).size(), 'Expected one full row for all the requests with the same fingerprint');
		List<LogEntry__c> rollupRows = findRollupRows(fingerprint);
		Assert.areEqual(1, rollupRows.size(), 'Expected one count row for the day');
		Assert.areEqual(BULK_REQUEST_COUNT, rollupRows.iterator().next().OccurrenceCount__c?.intValue(), 'Expected the count to equal the number of requests');
		for(LogEntry__c row : new SEL_LogEntry().findAllByMethod(classMethod))
		{
			Assert.isNotNull(row.Fingerprint__c, 'Expected no plain row for a request with a fingerprint, got ' + row);
		}
	}

	/**
	 * @description A request with a blank fingerprint is saved exactly as a request without one: a plain row with no
	 * fingerprint, with the same level, message, location, record, summary, origin and source.
	 *
	 * @see FLOW_WriteLog.writeLog
	 */
	@IsTest
	private static void shouldStoreAPlainRowWhenTheFingerprintIsBlank()
	{
		final String classMethod = FLOW_WriteLog_TEST.class.getName() + '.blankFingerprint';
		FLOW_WriteLog.DTO_Request blankRequest = newRequest(classMethod, UTIL_String.SPACE);
		blankRequest.recordId = UTIL_Random.randomId(Foobar__c.SObjectType);
		blankRequest.shortMessage = UTIL_Random.randomName();
		FLOW_WriteLog.DTO_Request requestWithoutFingerprint = newRequest(classMethod, null);
		requestWithoutFingerprint.message = blankRequest.message;
		requestWithoutFingerprint.recordId = blankRequest.recordId;
		requestWithoutFingerprint.shortMessage = blankRequest.shortMessage;
		LOG_Builder.ignoreTestMode = true;

		Test.startTest();
		FLOW_WriteLog.writeLog(new List<FLOW_WriteLog.DTO_Request> {blankRequest, requestWithoutFingerprint});
		Test.stopTest();

		List<LogEntry__c> rows = new SEL_LogEntry().findAllByMethod(classMethod);
		Assert.areEqual(2, rows.size(), 'Expected one plain row for each request');
		LogEntry__c firstRow = rows[0];
		LogEntry__c secondRow = rows[1];
		Assert.isNull(firstRow.Fingerprint__c, 'Expected no fingerprint on a row written with a blank fingerprint');
		Assert.areEqual('[Flow] ' + blankRequest.message, firstRow.Message__c, 'Expected the message with its Flow prefix');
		Assert.areEqual(blankRequest.recordId, firstRow.RecordId__c, 'Expected the record the Flow passed');
		for(SObjectField field : PLAIN_ROW_FIELDS)
		{
			Assert.areEqual(firstRow.get(field), secondRow.get(field), 'Expected the same value in ' + field + ' with a blank fingerprint and without one');
		}
	}

	/**
	 * @description A fingerprint longer than 200 characters is saved as its hash, and the entry's context keeps the
	 * key as the Flow gave it, so the hash can be matched back to the key.
	 *
	 * @see FLOW_WriteLog.writeLog
	 */
	@IsTest
	private static void shouldHashAFingerprintThatIsTooLongAndKeepTheKey()
	{
		final String classMethod = FLOW_WriteLog_TEST.class.getName() + '.longFingerprint';
		final String fingerprint = UTIL_Random.randomAlphanumeric(LOG_Builder.MAXIMUM_RAW_FINGERPRINT_LENGTH + 1);
		LOG_Builder.ignoreTestMode = true;

		Test.startTest();
		FLOW_WriteLog.writeLog(new List<FLOW_WriteLog.DTO_Request> {newRequest(classMethod, fingerprint)});
		Test.stopTest();

		Assert.isTrue(findDetailRows(fingerprint).isEmpty(), 'Expected the key not to be saved as given');
		List<LogEntry__c> detailRows = findDetailRows(UTIL_Crypto.generateSHA256Hash(fingerprint));
		Assert.areEqual(1, detailRows.size(), 'Expected one full row saved under the hash of the key');
		Map<String, Object> context = SEL_LogEntry.parseContextDataForTest(detailRows.iterator().next());
		Assert.areEqual(fingerprint, context?.get(LOG_Engine.CONTEXT_FINGERPRINT_SOURCE), 'Expected the context to keep the key as given');
	}

	/**
	 * @description A fingerprint that starts with the prefix the framework keeps for itself is saved as its hash, as it
	 * is for Apex, and the entry's context keeps the key as the Flow gave it.
	 *
	 * @see FLOW_WriteLog.writeLog
	 */
	@IsTest
	private static void shouldHashAReservedFingerprintAndKeepTheKey()
	{
		final String classMethod = FLOW_WriteLog_TEST.class.getName() + '.reservedFingerprint';
		final String fingerprint = LOG_Builder.RESERVED_FINGERPRINT_PREFIX + UTIL_Random.randomAlphanumeric(FINGERPRINT_KEY_LENGTH);
		LOG_Builder.ignoreTestMode = true;

		Test.startTest();
		FLOW_WriteLog.writeLog(new List<FLOW_WriteLog.DTO_Request> {newRequest(classMethod, fingerprint)});
		Test.stopTest();

		Assert.isTrue(findDetailRows(fingerprint).isEmpty(), 'Expected the key not to be saved as given');
		List<LogEntry__c> detailRows = findDetailRows(UTIL_Crypto.generateSHA256Hash(fingerprint));
		Assert.areEqual(1, detailRows.size(), 'Expected one full row saved under the hash of the key');
		Map<String, Object> context = SEL_LogEntry.parseContextDataForTest(detailRows.iterator().next());
		Assert.areEqual(fingerprint, context?.get(LOG_Engine.CONTEXT_FINGERPRINT_SOURCE), 'Expected the context to keep the key as given');
	}

	/**
	 * @description One call with requests for two different fingerprints and one blank fingerprint: each key gets its
	 * own full row and its own count, and the request with the blank fingerprint is a plain row.
	 *
	 * @see FLOW_WriteLog.writeLog
	 */
	@IsTest
	private static void shouldGroupEachFingerprintOfOneCallByItself()
	{
		final String classMethod = FLOW_WriteLog_TEST.class.getName() + '.twoFingerprints';
		final String firstFingerprint = UTIL_Random.randomAlphanumeric(FINGERPRINT_KEY_LENGTH);
		final String secondFingerprint = UTIL_Random.randomAlphanumeric(FINGERPRINT_KEY_LENGTH);
		List<FLOW_WriteLog.DTO_Request> dtoRequests = new List<FLOW_WriteLog.DTO_Request>
		{
				newRequest(classMethod, firstFingerprint),
				newRequest(classMethod, secondFingerprint),
				newRequest(classMethod, firstFingerprint),
				newRequest(classMethod, UTIL_String.EMPTY)
		};
		LOG_Builder.ignoreTestMode = true;

		Test.startTest();
		FLOW_WriteLog.writeLog(dtoRequests);
		Test.stopTest();

		Assert.areEqual(1, findDetailRows(firstFingerprint).size(), 'Expected one full row for the first fingerprint');
		Assert.areEqual(1, findDetailRows(secondFingerprint).size(), 'Expected one full row for the second fingerprint');
		Assert.areEqual(1, findRollupRows(firstFingerprint).size(), 'Expected one count row for the first fingerprint');
		Assert.areEqual(1, findRollupRows(secondFingerprint).size(), 'Expected one count row for the second fingerprint');
		Assert.areEqual(2, findRollupRows(firstFingerprint).iterator().next().OccurrenceCount__c?.intValue(), 'Expected the first fingerprint to count its two requests');
		Assert.areEqual(1, findRollupRows(secondFingerprint).iterator().next().OccurrenceCount__c?.intValue(), 'Expected the second fingerprint to count its one request');
		Integer plainRowCount = 0;
		for(LogEntry__c row : new SEL_LogEntry().findAllByMethod(classMethod))
		{
			plainRowCount += row.Fingerprint__c == null ? 1 : 0;
		}
		Assert.areEqual(1, plainRowCount, 'Expected one plain row, for the request with the blank fingerprint');
	}

	/**
	 * @description Builds an error request at the given location, with a random message and the given fingerprint.
	 *
	 * @param classMethod The location the entry is written at.
	 * @param fingerprint The fingerprint key, which may be blank or null.
	 *
	 * @return The request.
	 */
	private static FLOW_WriteLog.DTO_Request newRequest(String classMethod, String fingerprint)
	{
		FLOW_WriteLog.DTO_Request dtoRequest = new FLOW_WriteLog.DTO_Request();
		dtoRequest.classMethod = classMethod;
		dtoRequest.logLevel = LoggingLevel.ERROR.name();
		dtoRequest.message = UTIL_Random.randomDescription();
		dtoRequest.fingerprint = fingerprint;
		return dtoRequest;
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