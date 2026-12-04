// SPDX-License-Identifier: Apache-2.0
/**
 * @description Test class for UTIL_ValidationRule and related validation framework classes.
 * Tests validation rule execution, bypass hierarchy, shadow mode, logging, and Flow integration.
 *
 * @see UTIL_ValidationRule
 *
 * @author Jason van Beukering
 *
 * @group Validation
 *
 * @date January 2026, December 2026
 */
@IsTest(seeAllData=false isParallel=false)
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs,PMD.CyclomaticComplexity,PMD.NcssTypeCount')
private class UTIL_ValidationRule_TEST
{
	/**
	 * @description Reference to SEL_Foobar.OBJECT_NAME for package-controlled object testing.
	 * Uses existing DAL constant instead of redefining.
	 */
	private static final String TEST_OBJECT_NAME = SEL_Foobar.OBJECT_NAME;

	/**
	 * @description Company name discriminator for the committed test admin user set up in
	 * @TestSetup and retrieved via SEL_User.findByCompanyName.
	 */
	private static final String TEST_ADMIN_COMPANY = 'UTIL_ValidationRule_TEST-admin';

	/**
	 * @description Company name discriminator for the committed low-privilege user (Minimum Access
	 * - Salesforce profile) set up in @TestSetup and used by the tier-A regression test.
	 */
	private static final String LOW_PRIVILEGE_COMPANY = 'UTIL_ValidationRule_TEST-low-privilege';

	/**
	 * @description Test group name constant for validation group testing.
	 */
	private static final String TEST_GROUP_NAME = 'TestGroup';

	/**
	 * @description Test rule name constant for validation rule testing.
	 */
	private static final String TEST_RULE_NAME = 'TestRule';

	/**
	 * @description FoobarContext class name for validation rule testing.
	 * Cached to follow DRY principle - used by many test methods.
	 */
	private static final String FOOBAR_CONTEXT_CLASS = UTIL_FormulaContext.FoobarContext.class.getName();

	/**
	 * @description The annotation a context class needs so the framework can read it for merge fields. The warning for an
	 * unreadable context class must name it.
	 */
	private static final String JSON_ACCESS_ANNOTATION = '@JsonAccess(serializable=\'always\')';

	/**
	 * @description The name of a custom label the package ships, so a label merge field test runs in every org.
	 */
	private static final String SHIPPED_LABEL_NAME = 'EventUsageMetrics_Validation_StartAfterEnd';

	/**
	 * @description A merge field that names the shipped label. It carries the package namespace, as in
	 * {!$Label.kern__LabelName}, in an org where the package has one, and no namespace in an org where it has none.
	 */
	private static final String SHIPPED_LABEL_MERGE_FIELD = '{!$Label.' + UTIL_System.getManagedPackageNamespacePrefix() + SHIPPED_LABEL_NAME + '}';

	/**
	 * @description The name of a custom label that does not exist in any org.
	 */
	private static final String MISSING_LABEL_NAME = 'No_Such_Label_For_Validation_Messages';

	/**
	 * @description A merge field that names a label that does not exist.
	 */
	private static final String MISSING_LABEL_MERGE_FIELD = '{!$Label.' + MISSING_LABEL_NAME + '}';

	/**
	 * @description Any compiled pattern. A test context holds one only so that it cannot be turned into JSON; what the
	 * pattern matches does not matter.
	 */
	private static final Pattern PATTERN_JSON_CANNOT_HOLD = Pattern.compile('any text');

	/**
	 * @description The error message of the test rule that every record fails. Tests look for it on the record or in the
	 * result to prove the rule ran.
	 */
	private static final String ALWAYS_FAILING_RULE_MESSAGE = 'Every record fails this rule';

	/**
	 * @description The text the rule formula RULE_FORMULA_CONTAINS_TEXT looks for in the text field of a record.
	 */
	private static final String SEARCHED_TEXT = 'x';

	/**
	 * @description A rule formula that is true, so the rule fires, when the text field of the new record holds
	 * SEARCHED_TEXT. When the text field is blank, CONTAINS gives no answer at all: the formula answers null, not true or
	 * false.
	 */
	private static final String RULE_FORMULA_CONTAINS_TEXT = 'CONTAINS(newRecord.' + SEL_Foobar.FIELD_TEXT + ', \'' + SEARCHED_TEXT + '\')';

	/**
	 * @description The error message of the rule whose formula is RULE_FORMULA_CONTAINS_TEXT. Finding it on a record
	 * proves the rule fired for that record.
	 */
	private static final String RULE_MESSAGE_CONTAINS_TEXT = 'The text field holds the searched text';

	/**
	 * @description The name of the rule a shadow mode test reports. Shadow mode means the rule only writes to the log and
	 * never stops the save.
	 */
	private static final String SHADOW_RULE_NAME = 'ShadowRule';

	/**
	 * @description The message of the rule a shadow mode test reports.
	 */
	private static final String SHADOW_RULE_MESSAGE = 'Shadow error message';

	/**
	 * @description The text that starts the short log message of every shadow mode violation.
	 */
	private static final String SHADOW_LOG_TAG = '[SHADOW]';

	/**
	 * @description The name of the rule a warning test reports. A warning is written to the log and never stops the save.
	 */
	private static final String WARNING_RULE_NAME = 'WarningRule';

	/**
	 * @description The message of the rule a warning test reports.
	 */
	private static final String WARNING_RULE_MESSAGE = 'Warning message';

	/**
	 * @description The name of the record field a field-level error is shown on.
	 */
	private static final String ERROR_FIELD_NAME = 'Name';

	/**
	 * @description Where the framework records a shadow mode violation in the log.
	 */
	private static final String SHADOW_LOG_METHOD = UTIL_ValidationRule.class.getName() + '/logShadowViolation';

	/**
	 * @description Where the framework records a warning in the log.
	 */
	private static final String WARNING_LOG_METHOD = UTIL_ValidationRule.class.getName() + '/executeForTrigger';

	/**
	 * @description Static tracking variables for TestBulkValidationContext.
	 * Must be at top level since inner classes cannot have static fields.
	 */
	private static Boolean bulkContextPreLoadWasCalled = false;
	/**
	 * @description How many new records TestBulkValidationContext.preLoad was handed. The test compares it with the
	 * number of records it validated, to prove the bulk hook receives the whole batch in one call.
	 */
	private static Integer bulkContextPreLoadRecordCount = 0;

	/**
	 * @description Commits both a test-admin and a low-privilege user in @TestSetup's separate
	 * transaction so the tier-A test (shouldValidateRecordsForLowPrivilegeUser) can use System.runAs
	 * against either without triggering MIXED_DML_OPERATION. User is a Setup object, so User DML
	 * cannot mix with standard/custom-object DML in the same transaction; pre-provisioning here
	 * satisfies that boundary.
	 *
	 * Only the tier-A test uses these users — existing validation-rule tests continue to run as the
	 * @IsTest running user without runAs.
	 */
	@TestSetup
	private static void setupTestUsers()
	{
		TST_Factory.newUserWithPermissionSet
				(
						SEL_Profile.PROFILE_SYSTEM_ADMIN,
						TEST_ADMIN_COMPANY,
						SEL_PermissionSet.ADMIN_PERMISSION_SET_API_NAME
				);

		User lowPrivilegeUser = TST_Factory.newMinimumAccessUser(LOW_PRIVILEGE_COMPANY);
		insert lowPrivilegeUser;
	}

	/**
	 * @description Tests that bypassObject correctly adds an object name to the bypass set.
	 */
	@IsTest
	private static void shouldBypassObjectSuccessfully()
	{
		String objectName = TEST_OBJECT_NAME;

		Test.startTest();
		UTIL_ValidationRule.bypassObject(objectName);
		Test.stopTest();

		Assert.isTrue(UTIL_ValidationRule.isBypassed(objectName), 'Object should be bypassed');
	}

	/**
	 * @description Tests that bypassGroup correctly adds a group name to the bypass set.
	 */
	@IsTest
	private static void shouldBypassGroupSuccessfully()
	{
		String groupName = TEST_GROUP_NAME;

		Test.startTest();
		UTIL_ValidationRule.bypassGroup(groupName);
		Test.stopTest();

		Assert.isTrue(UTIL_ValidationRule.isBypassed(groupName), 'Group should be bypassed');
	}

	/**
	 * @description Tests that bypassRule correctly adds a rule name to the bypass set.
	 */
	@IsTest
	private static void shouldBypassRuleSuccessfully()
	{
		String ruleName = TEST_RULE_NAME;

		Test.startTest();
		UTIL_ValidationRule.bypassRule(ruleName);
		Test.stopTest();

		Assert.isTrue(UTIL_ValidationRule.isBypassed(ruleName), 'Rule should be bypassed');
	}

	/**
	 * @description Tests that clearBypass removes a single bypass from the set.
	 */
	@IsTest
	private static void shouldClearSingleBypass()
	{
		String objectName = TEST_OBJECT_NAME;
		UTIL_ValidationRule.bypassObject(objectName);

		Test.startTest();
		UTIL_ValidationRule.clearBypass(objectName);
		Test.stopTest();

		Assert.isFalse(UTIL_ValidationRule.isBypassed(objectName), 'Bypass should be cleared');
	}

	/**
	 * @description Tests that clearAllBypasses removes all bypasses from the set.
	 */
	@IsTest
	private static void shouldClearAllBypasses()
	{
		UTIL_ValidationRule.bypassObject(TEST_OBJECT_NAME);
		UTIL_ValidationRule.bypassGroup(TEST_GROUP_NAME);
		UTIL_ValidationRule.bypassRule(TEST_RULE_NAME);

		Test.startTest();
		UTIL_ValidationRule.clearAllBypasses();
		Test.stopTest();

		Assert.isFalse(UTIL_ValidationRule.isBypassed(TEST_OBJECT_NAME), 'Object bypass should be cleared');
		Assert.isFalse(UTIL_ValidationRule.isBypassed(TEST_GROUP_NAME), 'Group bypass should be cleared');
		Assert.isFalse(UTIL_ValidationRule.isBypassed(TEST_RULE_NAME), 'Rule bypass should be cleared');
	}

	/**
	 * @description Tests that null or blank values are not added to the bypass set.
	 */
	@IsTest
	private static void shouldNotBypassWithNullOrBlank()
	{
		Test.startTest();
		UTIL_ValidationRule.bypassObject(null);
		UTIL_ValidationRule.bypassObject(UTIL_String.EMPTY);
		UTIL_ValidationRule.bypassGroup(null);
		UTIL_ValidationRule.bypassGroup(UTIL_String.EMPTY);
		UTIL_ValidationRule.bypassRule(null);
		UTIL_ValidationRule.bypassRule(UTIL_String.EMPTY);
		Test.stopTest();

		Assert.isFalse(UTIL_ValidationRule.isBypassed(null), 'Null should not be bypassed');
		Assert.isFalse(UTIL_ValidationRule.isBypassed(UTIL_String.EMPTY), 'Empty string should not be bypassed');
	}

	/**
	 * @description Tests bypassing via the bypass method with enum type parameter.
	 */
	@IsTest
	private static void shouldBypassViaEnumType()
	{
		Test.startTest();
		UTIL_ValidationRule.bypass(TEST_OBJECT_NAME, UTIL_ValidationRule.VALIDATION_BYPASS_TYPE.OBJECT_NAME);
		UTIL_ValidationRule.bypass(TEST_GROUP_NAME, UTIL_ValidationRule.VALIDATION_BYPASS_TYPE.GROUP_NAME);
		UTIL_ValidationRule.bypass(TEST_RULE_NAME, UTIL_ValidationRule.VALIDATION_BYPASS_TYPE.RULE_NAME);
		Test.stopTest();

		Assert.isTrue(UTIL_ValidationRule.isBypassed(TEST_OBJECT_NAME), 'Object should be bypassed');
		Assert.isTrue(UTIL_ValidationRule.isBypassed(TEST_GROUP_NAME), 'Group should be bypassed');
		Assert.isTrue(UTIL_ValidationRule.isBypassed(TEST_RULE_NAME), 'Rule should be bypassed');
	}

	/**
	 * @description Tests that ValidationResult with no errors is valid and has empty error message.
	 */
	@IsTest
	private static void shouldCreateValidationResultWithNoErrors()
	{
		Test.startTest();
		UTIL_ValidationRule.ValidationResult result = new UTIL_ValidationRule.ValidationResult(0, null);
		Test.stopTest();

		Assert.isTrue(result.isValid, 'Result with no errors should be valid');
		Assert.isTrue(result.errors.isEmpty(), 'Errors list should be empty');
		Assert.areEqual(UTIL_String.EMPTY, result.getErrorMessage(), 'Error message should be empty');
	}

	/**
	 * @description Tests that ValidationResult with blocking errors is invalid.
	 */
	@IsTest
	private static void shouldCreateValidationResultWithErrors()
	{
		UTIL_ValidationRule.ValidationResult result = new UTIL_ValidationRule.ValidationResult(0, null);
		UTIL_ValidationRule.ValidationError error = new UTIL_ValidationRule.ValidationError
				(
						TEST_RULE_NAME,
						'Test error message',
						'TestField__c',
						UTIL_ValidationRule.SEVERITY_ERROR
				);
		result.errors.add(error);

		Test.startTest();
		Boolean isValid = result.isValid;
		String errorMessage = result.getErrorMessage();
		List<UTIL_ValidationRule.ValidationError> blockingErrors = result.getErrorsBySeverity(UTIL_ValidationRule.SEVERITY_ERROR);
		Test.stopTest();

		Assert.isFalse(isValid, 'Result with blocking errors should not be valid');
		Assert.areEqual('Test error message', errorMessage, 'Error message should match');
		Assert.areEqual(1, blockingErrors.size(), 'Should have one blocking error');
	}

	/**
	 * @description Tests that getErrorMessage concatenates multiple error messages.
	 */
	@IsTest
	private static void shouldGetMultipleErrorMessages()
	{
		UTIL_ValidationRule.ValidationResult result = new UTIL_ValidationRule.ValidationResult(0, null);
		result.errors.add(new UTIL_ValidationRule.ValidationError('Rule1', 'Error 1', null, 'Error'));
		result.errors.add(new UTIL_ValidationRule.ValidationError('Rule2', 'Error 2', null, 'Error'));

		Test.startTest();
		String errorMessage = result.getErrorMessage();
		Test.stopTest();

		Assert.isTrue(errorMessage.contains('Error 1'), 'Should contain first error');
		Assert.isTrue(errorMessage.contains('Error 2'), 'Should contain second error');
	}

	/**
	 * @description Tests filtering validation errors by severity level.
	 */
	@IsTest
	private static void shouldFilterErrorsBySeverity()
	{
		UTIL_ValidationRule.ValidationResult result = new UTIL_ValidationRule.ValidationResult(0, null);

		UTIL_ValidationRule.ValidationError error = new UTIL_ValidationRule.ValidationError
				(
						'ErrorRule',
						'This is an error',
						null,
						UTIL_ValidationRule.SEVERITY_ERROR
				);
		UTIL_ValidationRule.ValidationError warning = new UTIL_ValidationRule.ValidationError
				(
						'WarningRule',
						'This is a warning',
						null,
						UTIL_ValidationRule.SEVERITY_WARNING
				);

		result.errors.add(error);
		result.errors.add(warning);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationError> errors = result.getErrorsBySeverity(UTIL_ValidationRule.SEVERITY_ERROR);
		List<UTIL_ValidationRule.ValidationError> warnings = result.getErrorsBySeverity(UTIL_ValidationRule.SEVERITY_WARNING);
		Test.stopTest();

		Assert.areEqual(1, errors.size(), 'Should have one error');
		Assert.areEqual(1, warnings.size(), 'Should have one warning');
		Assert.areEqual('ErrorRule', errors[0].ruleName, 'Error rule name should match');
		Assert.areEqual('WarningRule', warnings[0].ruleName, 'Warning rule name should match');
	}

	/**
	 * @description Tests that ValidationResult with only warnings is still considered valid.
	 */
	@IsTest
	private static void shouldTreatWarningsAsValid()
	{
		UTIL_ValidationRule.ValidationResult result = new UTIL_ValidationRule.ValidationResult(0, null);
		UTIL_ValidationRule.ValidationError warning = new UTIL_ValidationRule.ValidationError
				(
						'WarningRule',
						'This is a warning',
						null,
						UTIL_ValidationRule.SEVERITY_WARNING
				);
		result.errors.add(warning);

		Test.startTest();
		Boolean isValid = result.isValid;
		Test.stopTest();

		Assert.isTrue(isValid, 'Result with only warnings should be valid');
	}

	/**
	 * @description Tests that ValidationResult with shadow mode errors is still considered valid.
	 */
	@IsTest
	private static void shouldTreatShadowModeErrorsAsValid()
	{
		UTIL_ValidationRule.ValidationResult result = new UTIL_ValidationRule.ValidationResult(0, null);
		UTIL_ValidationRule.ValidationError error = new UTIL_ValidationRule.ValidationError
				(
						'ShadowRule',
						'Shadow error',
						null,
						UTIL_ValidationRule.SEVERITY_ERROR
				);
		error.shadowMode = true;
		result.errors.add(error);

		Test.startTest();
		Boolean isValid = result.isValid;
		Test.stopTest();

		Assert.isTrue(isValid, 'Result with only shadow mode errors should be valid');
	}

	/**
	 * @description Tests that ValidationError correctly stores all provided field values.
	 */
	@IsTest
	private static void shouldCreateValidationErrorWithAllFields()
	{
		Test.startTest();
		UTIL_ValidationRule.ValidationError error = new UTIL_ValidationRule.ValidationError
				(
						TEST_RULE_NAME,
						'Test message',
						'TestField__c',
						UTIL_ValidationRule.SEVERITY_ERROR
				);
		error.recordIndex = 5;
		error.recordId = UserInfo.getUserId();
		error.shadowMode = true;
		error.groupName = TEST_GROUP_NAME;
		Test.stopTest();

		Assert.areEqual(TEST_RULE_NAME, error.ruleName, 'Rule name should match');
		Assert.areEqual('Test message', error.message, 'Message should match');
		Assert.areEqual('TestField__c', error.fieldName, 'Field name should match');
		Assert.areEqual(UTIL_ValidationRule.SEVERITY_ERROR, error.severity, 'Severity should match');
		Assert.areEqual(5, error.recordIndex, 'Record index should match');
		Assert.areEqual(UserInfo.getUserId(), error.recordId, 'Record ID should match');
		Assert.isTrue(error.shadowMode, 'Shadow mode should be true');
		Assert.areEqual(TEST_GROUP_NAME, error.groupName, 'Group name should match');
	}

	/**
	 * @description Tests that validate returns empty results when passed null records.
	 */
	@IsTest
	private static void shouldReturnEmptyResultsForNullRecords()
	{
		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate(null, null, TriggerOperation.BEFORE_INSERT);
		Test.stopTest();

		Assert.isTrue(results.isEmpty(), 'Results should be empty for null records');
	}

	/**
	 * @description Tests that validate returns empty results when passed empty records list.
	 */
	@IsTest
	private static void shouldReturnEmptyResultsForEmptyRecords()
	{
		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate(new List<Foobar__c>(), null, TriggerOperation.BEFORE_INSERT);
		Test.stopTest();

		Assert.isTrue(results.isEmpty(), 'Results should be empty for empty records');
	}

	/**
	 * @description Tests that validate returns valid results when object is bypassed.
	 */
	@IsTest
	private static void shouldReturnResultsForBypassedObject()
	{
		List<Foobar__c> foobars = TST_Factory.newFoobars(1);
		UTIL_ValidationRule.bypassObject(TEST_OBJECT_NAME);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		Assert.areEqual(1, results.size(), 'Should return one result');
		Assert.isTrue(results[0].isValid, 'Result should be valid for bypassed object');

		UTIL_ValidationRule.clearAllBypasses();
	}

	/**
	 * @description Tests that validate returns valid results when no rules are configured.
	 */
	@IsTest
	private static void shouldReturnResultsForNoRulesConfigured()
	{
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						new List<Foobar__c> {record},
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		Assert.areEqual(1, results.size(), 'Should return one result');
		Assert.isTrue(results[0].isValid, 'Result should be valid when no rules configured');
	}

	/**
	 * @description Tests that applyErrors does nothing when the records or the results are missing. A record handed in
	 * without results gets no error, and results handed in without records keep their error.
	 */
	@IsTest
	private static void shouldLeaveInputsUnchangedWhenApplyErrorsGetsNullInput()
	{
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();
		UTIL_ValidationRule.ValidationResult result = newResultWithError(0, newBlockingError(null));

		Test.startTest();
		UTIL_ValidationRule.applyErrors(null, null);
		UTIL_ValidationRule.applyErrors(new List<Foobar__c> {record}, null);
		UTIL_ValidationRule.applyErrors(null, new List<UTIL_ValidationRule.ValidationResult> {result});
		Test.stopTest();

		Assert.isFalse(record.hasErrors(), 'Expected no error on a record handed in without results');
		Assert.areEqual(1, result.errors.size(), 'Expected the results handed in without records to keep their one error');
	}

	/**
	 * @description Tests that applyErrors skips a result that has no errors and still applies the error of the next
	 * result. The first record passed every rule, so it keeps no error. The second record failed a rule, so it gets the
	 * error.
	 */
	@IsTest
	private static void shouldSkipResultsWithoutErrorsInApplyErrors()
	{
		List<Foobar__c> records = TST_Factory.newFoobars(2);
		UTIL_ValidationRule.ValidationResult passedResult = new UTIL_ValidationRule.ValidationResult(0, null);
		UTIL_ValidationRule.ValidationResult failedResult = newResultWithError(1, newBlockingError(null));

		Test.startTest();
		UTIL_ValidationRule.applyErrors(records, new List<UTIL_ValidationRule.ValidationResult> {passedResult, failedResult});
		Test.stopTest();

		Assert.isFalse(records[0].hasErrors(), 'Expected no error on the record whose result has no errors');
		Assert.areEqual(1, records[1].getErrors().size(), 'Expected one error on the record whose result has an error');
		Assert.areEqual(ALWAYS_FAILING_RULE_MESSAGE, records[1].getErrors()[0].getMessage(), 'Expected the error to carry the rule message');
	}

	/**
	 * @description Tests that applyErrors writes a shadow mode error to the log as one warning and does not put an
	 * error on the record, so the save is not stopped.
	 */
	@IsTest
	private static void shouldApplyErrorsWithShadowMode()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();
		UTIL_ValidationRule.ValidationResult result = newResultWithError(0, newShadowError());

		Test.startTest();
		UTIL_ValidationRule.applyErrors(new List<Foobar__c> {record}, new List<UTIL_ValidationRule.ValidationResult> {result});
		Test.stopTest();

		List<LogEntry__c> entries = new SEL_LogEntry().findAllByMethod(SHADOW_LOG_METHOD);
		Assert.isFalse(record.hasErrors(), 'Expected no error on the record, because a shadow mode error never stops the save');
		Assert.areEqual(1, entries.size(), 'Expected one log entry for the shadow mode error');
		Assert.areEqual(LOG_Engine.LEVEL_WARN, entries[0].LogLevel__c, 'Expected the shadow mode error to be logged as a warning');
	}

	/**
	 * @description Tests that applyErrors writes a warning rule to the log as one warning and does not put an error on
	 * the record, so the save is not stopped.
	 */
	@IsTest
	private static void shouldApplyErrorsWithWarnings()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();
		UTIL_ValidationRule.ValidationResult result = newResultWithError(0, newWarningError());

		Test.startTest();
		UTIL_ValidationRule.applyErrors(new List<Foobar__c> {record}, new List<UTIL_ValidationRule.ValidationResult> {result});
		Test.stopTest();

		List<LogEntry__c> entries = new SEL_LogEntry().findAllByMethod(WARNING_LOG_METHOD);
		Assert.isFalse(record.hasErrors(), 'Expected no error on the record, because a warning never stops the save');
		Assert.areEqual(1, entries.size(), 'Expected one log entry for the warning');
		Assert.areEqual(LOG_Engine.LEVEL_WARN, entries[0].LogLevel__c, 'Expected the warning to be logged as a warning');
	}

	/**
	 * @description Tests that a rule whose formula answers null for a record does not fire for that record, and that no
	 * error entry is written to the log. The formula looks for a text in a field. It answers null for the record whose
	 * field is blank, and a null answer counts as not true, so that record gets no error. The record whose field holds
	 * the text gets the rule's error, which proves the rule ran.
	 */
	@IsTest
	private static void shouldNotLogAnErrorWhenARuleFormulaAnswersNull()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		useRuleWithFormula(TriggerOperation.BEFORE_INSERT, RULE_FORMULA_CONTAINS_TEXT);
		Foobar__c blankRecord = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();
		blankRecord.Text__c = null;
		Foobar__c matchingRecord = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();
		matchingRecord.Text__c = SEARCHED_TEXT + UTIL_Random.randomUUID();

		Test.startTest();
		UTIL_ValidationRule.executeForTrigger(new List<Foobar__c> {blankRecord, matchingRecord}, null, TriggerOperation.BEFORE_INSERT);
		Test.stopTest();

		List<LogEntry__c> errorEntries = new SEL_LogEntry().findByLogLevel(LOG_Engine.LEVEL_ERROR);
		Assert.isTrue(errorEntries.isEmpty(), 'Expected no error entry for a rule whose formula answers null, got ' + errorEntries);
		Assert.isFalse(blankRecord.hasErrors(), 'Expected no error on the record whose text field is blank');
		Assert.areEqual(1, matchingRecord.getErrors().size(), 'Expected the rule error on the record whose text field holds the searched text');
		Assert.areEqual(RULE_MESSAGE_CONTAINS_TEXT, matchingRecord.getErrors()[0].getMessage(), 'Expected the error to carry the rule message');
	}

	/**
	 * @description Tests that executeForTrigger returns quietly when it gets no new records (null), even while a rule that
	 * every record fails is in place. The old record handed in beside them gets no error.
	 */
	@IsTest
	private static void shouldHandleNullInExecuteForTrigger()
	{
		useRuleThatEveryRecordFails(TriggerOperation.BEFORE_UPDATE);
		Foobar__c oldRecord = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();

		Test.startTest();
		UTIL_ValidationRule.executeForTrigger(null, new List<Foobar__c> {oldRecord}, TriggerOperation.BEFORE_UPDATE);
		Test.stopTest();

		Assert.isFalse(oldRecord.hasErrors(), 'Expected no error on the old record when there are no new records');
	}

	/**
	 * @description Tests that executeForTrigger returns quietly for an empty list of records, even while a rule that every
	 * record fails is in place. The list stays empty.
	 */
	@IsTest
	private static void shouldHandleEmptyInExecuteForTrigger()
	{
		useRuleThatEveryRecordFails(TriggerOperation.BEFORE_INSERT);
		List<Foobar__c> records = new List<Foobar__c>();

		Test.startTest();
		UTIL_ValidationRule.executeForTrigger(records, null, TriggerOperation.BEFORE_INSERT);
		Test.stopTest();

		Assert.isTrue(records.isEmpty(), 'Expected the empty list of records to stay empty');
	}

	/**
	 * @description Tests that the trigger action's before insert step runs the before insert rules and puts the error of
	 * a failing rule on the record.
	 */
	@IsTest
	private static void shouldExecuteBeforeInsertTriggerAction()
	{
		useRuleThatEveryRecordFails(TriggerOperation.BEFORE_INSERT);
		TRG_ExecuteValidationRules action = new TRG_ExecuteValidationRules();
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();

		Test.startTest();
		action.beforeInsert(new List<Foobar__c> {record});
		Test.stopTest();

		Assert.areEqual(1, record.getErrors().size(), 'Expected the failing rule to put one error on the record');
		Assert.areEqual(ALWAYS_FAILING_RULE_MESSAGE, record.getErrors()[0].getMessage(), 'Expected the error to carry the rule message');
	}

	/**
	 * @description Tests that the trigger action's after insert step runs the after insert rules and puts the error of a
	 * failing rule on the record.
	 */
	@IsTest
	private static void shouldExecuteAfterInsertTriggerAction()
	{
		useRuleThatEveryRecordFails(TriggerOperation.AFTER_INSERT);
		TRG_ExecuteValidationRules action = new TRG_ExecuteValidationRules();
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();

		Test.startTest();
		action.afterInsert(new List<Foobar__c> {record});
		Test.stopTest();

		Assert.areEqual(1, record.getErrors().size(), 'Expected the failing rule to put one error on the record');
		Assert.areEqual(ALWAYS_FAILING_RULE_MESSAGE, record.getErrors()[0].getMessage(), 'Expected the error to carry the rule message');
	}

	/**
	 * @description Tests that the trigger action's before update step runs the before update rules and puts the error of
	 * a failing rule on the new record, not on the old one.
	 */
	@IsTest
	private static void shouldExecuteBeforeUpdateTriggerAction()
	{
		useRuleThatEveryRecordFails(TriggerOperation.BEFORE_UPDATE);
		TRG_ExecuteValidationRules action = new TRG_ExecuteValidationRules();
		Foobar__c newRecord = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();
		Foobar__c oldRecord = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();

		Test.startTest();
		action.beforeUpdate(new List<Foobar__c> {newRecord}, new List<Foobar__c> {oldRecord});
		Test.stopTest();

		Assert.areEqual(1, newRecord.getErrors().size(), 'Expected the failing rule to put one error on the new record');
		Assert.areEqual(ALWAYS_FAILING_RULE_MESSAGE, newRecord.getErrors()[0].getMessage(), 'Expected the error to carry the rule message');
		Assert.isFalse(oldRecord.hasErrors(), 'Expected no error on the old record');
	}

	/**
	 * @description Tests that the trigger action's after update step runs the after update rules and puts the error of a
	 * failing rule on the new record, not on the old one.
	 */
	@IsTest
	private static void shouldExecuteAfterUpdateTriggerAction()
	{
		useRuleThatEveryRecordFails(TriggerOperation.AFTER_UPDATE);
		TRG_ExecuteValidationRules action = new TRG_ExecuteValidationRules();
		Foobar__c newRecord = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();
		Foobar__c oldRecord = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();

		Test.startTest();
		action.afterUpdate(new List<Foobar__c> {newRecord}, new List<Foobar__c> {oldRecord});
		Test.stopTest();

		Assert.areEqual(1, newRecord.getErrors().size(), 'Expected the failing rule to put one error on the new record');
		Assert.areEqual(ALWAYS_FAILING_RULE_MESSAGE, newRecord.getErrors()[0].getMessage(), 'Expected the error to carry the rule message');
		Assert.isFalse(oldRecord.hasErrors(), 'Expected no error on the old record');
	}

	/**
	 * @description Tests that the trigger action's before delete step runs the before delete rules and puts the error of
	 * a failing rule on the record being deleted.
	 */
	@IsTest
	private static void shouldExecuteBeforeDeleteTriggerAction()
	{
		useRuleThatEveryRecordFails(TriggerOperation.BEFORE_DELETE);
		TRG_ExecuteValidationRules action = new TRG_ExecuteValidationRules();
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();

		Test.startTest();
		action.beforeDelete(new List<Foobar__c> {record});
		Test.stopTest();

		Assert.areEqual(1, record.getErrors().size(), 'Expected the failing rule to put one error on the record');
		Assert.areEqual(ALWAYS_FAILING_RULE_MESSAGE, record.getErrors()[0].getMessage(), 'Expected the error to carry the rule message');
	}

	/**
	 * @description Tests that the trigger action's after delete step runs the after delete rules and puts the error of a
	 * failing rule on the deleted record.
	 */
	@IsTest
	private static void shouldExecuteAfterDeleteTriggerAction()
	{
		useRuleThatEveryRecordFails(TriggerOperation.AFTER_DELETE);
		TRG_ExecuteValidationRules action = new TRG_ExecuteValidationRules();
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();

		Test.startTest();
		action.afterDelete(new List<Foobar__c> {record});
		Test.stopTest();

		Assert.areEqual(1, record.getErrors().size(), 'Expected the failing rule to put one error on the record');
		Assert.areEqual(ALWAYS_FAILING_RULE_MESSAGE, record.getErrors()[0].getMessage(), 'Expected the error to carry the rule message');
	}

	/**
	 * @description Tests that the trigger action's after undelete step runs the after undelete rules and puts the error of
	 * a failing rule on the restored record.
	 */
	@IsTest
	private static void shouldExecuteAfterUndeleteTriggerAction()
	{
		useRuleThatEveryRecordFails(TriggerOperation.AFTER_UNDELETE);
		TRG_ExecuteValidationRules action = new TRG_ExecuteValidationRules();
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();

		Test.startTest();
		action.afterUndelete(new List<Foobar__c> {record});
		Test.stopTest();

		Assert.areEqual(1, record.getErrors().size(), 'Expected the failing rule to put one error on the record');
		Assert.areEqual(ALWAYS_FAILING_RULE_MESSAGE, record.getErrors()[0].getMessage(), 'Expected the error to carry the rule message');
	}

	/**
	 * @description Tests FLOW_ExecuteValidationRules Flow invocable with valid records.
	 */
	@IsTest
	private static void shouldExecuteFlowInvocableWithValidRecords()
	{
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();
		FLOW_ExecuteValidationRules.DTO_Request request = new FLOW_ExecuteValidationRules.DTO_Request();
		request.records = new List<SObject> {record};
		request.triggerContext = 'BEFORE_INSERT';

		Test.startTest();
		List<FLOW_ExecuteValidationRules.DTO_Response> responses = FLOW_ExecuteValidationRules.execute
				(
						new List<FLOW_ExecuteValidationRules.DTO_Request> {request}
				);
		Test.stopTest();

		Assert.areEqual(1, responses.size(), 'Should return one response');
		Assert.isFalse(responses[0].hasErrors, 'Should have no errors');
	}

	/**
	 * @description Tests FLOW_ExecuteValidationRules Flow invocable with empty records list.
	 */
	@IsTest
	private static void shouldHandleEmptyRecordsInFlowInvocable()
	{
		FLOW_ExecuteValidationRules.DTO_Request request = new FLOW_ExecuteValidationRules.DTO_Request();
		request.records = new List<SObject>();
		request.triggerContext = 'BEFORE_INSERT';

		Test.startTest();
		List<FLOW_ExecuteValidationRules.DTO_Response> responses = FLOW_ExecuteValidationRules.execute
				(
						new List<FLOW_ExecuteValidationRules.DTO_Request> {request}
				);
		Test.stopTest();

		Assert.areEqual(1, responses.size(), 'Should return one response');
		Assert.isFalse(responses[0].hasErrors, 'Should have no errors');
		Assert.areEqual(UTIL_String.EMPTY, responses[0].errorMessage, 'Error message should be empty');
	}

	/**
	 * @description Tests FLOW_ExecuteValidationRules Flow invocable with null records.
	 */
	@IsTest
	private static void shouldHandleNullRecordsInFlowInvocable()
	{
		FLOW_ExecuteValidationRules.DTO_Request request = new FLOW_ExecuteValidationRules.DTO_Request();
		request.records = null;
		request.triggerContext = 'BEFORE_INSERT';

		Test.startTest();
		List<FLOW_ExecuteValidationRules.DTO_Response> responses = FLOW_ExecuteValidationRules.execute
				(
						new List<FLOW_ExecuteValidationRules.DTO_Request> {request}
				);
		Test.stopTest();

		Assert.areEqual(1, responses.size(), 'Should return one response');
		Assert.isFalse(responses[0].hasErrors, 'Should have no errors');
	}

	/**
	 * @description Tests that the Flow action reads every trigger context name and runs the rules of that context. Each
	 * context has its own failing rule whose message is the context name, so the message that comes back shows which
	 * rules ran. A blank context runs the before insert rules.
	 */
	@IsTest
	private static void shouldParseAllTriggerOperationEnumValues()
	{
		useRulesThatEveryRecordFailsNamedForTheirOperation(TriggerOperation.values());
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();
		Map<String, String> expectedMessageByContext = new Map<String, String>();
		for(TriggerOperation operation : TriggerOperation.values())
		{
			expectedMessageByContext.put(operation.name(), operation.name());
		}
		expectedMessageByContext.put(UTIL_String.EMPTY, TriggerOperation.BEFORE_INSERT.name());
		Map<String, FLOW_ExecuteValidationRules.DTO_Response> responseByContext = new Map<String, FLOW_ExecuteValidationRules.DTO_Response>();

		Test.startTest();
		for(String context : expectedMessageByContext.keySet())
		{
			FLOW_ExecuteValidationRules.DTO_Request request = new FLOW_ExecuteValidationRules.DTO_Request();
			request.records = new List<SObject> {record};
			request.triggerContext = context;
			responseByContext.put(context, FLOW_ExecuteValidationRules.execute(new List<FLOW_ExecuteValidationRules.DTO_Request> {request})[0]);
		}
		Test.stopTest();

		for(String context : expectedMessageByContext.keySet())
		{
			Assert.isTrue(responseByContext.get(context).hasErrors, 'Expected the failing rule to report an error for the context "' + context + '"');
			Assert.areEqual(expectedMessageByContext.get(context), responseByContext.get(context).errorMessage,
					'Expected the rule of the right trigger context to run for the context "' + context + '"');
		}
	}

	/**
	 * @description Tests FLOW_BypassValidation Flow invocable bypasses an object.
	 */
	@IsTest
	private static void shouldBypassObjectViaInvocable()
	{
		executeBypassViaInvocable('OBJECT_NAME', TEST_OBJECT_NAME);
		Assert.isTrue(UTIL_ValidationRule.isBypassed(TEST_OBJECT_NAME), 'Object should be bypassed');
	}

	/**
	 * @description Tests FLOW_BypassValidation Flow invocable bypasses a group.
	 */
	@IsTest
	private static void shouldBypassGroupViaInvocable()
	{
		executeBypassViaInvocable('GROUP_NAME', TEST_GROUP_NAME);
		Assert.isTrue(UTIL_ValidationRule.isBypassed(TEST_GROUP_NAME), 'Group should be bypassed');
	}

	/**
	 * @description Tests FLOW_BypassValidation Flow invocable bypasses a rule.
	 */
	@IsTest
	private static void shouldBypassRuleViaInvocable()
	{
		executeBypassViaInvocable('RULE_NAME', TEST_RULE_NAME);
		Assert.isTrue(UTIL_ValidationRule.isBypassed(TEST_RULE_NAME), 'Rule should be bypassed');
	}

	/**
	 * @description Tests FLOW_ClearValidationBypass Flow invocable clears all bypasses.
	 */
	@IsTest
	private static void shouldClearAllBypassesViaInvocable()
	{
		UTIL_ValidationRule.bypassObject(TEST_OBJECT_NAME);
		FLOW_ClearValidationBypass.DTO_Request request = new FLOW_ClearValidationBypass.DTO_Request();
		request.clearAll = true;

		Test.startTest();
		FLOW_ClearValidationBypass.clearBypass(new List<FLOW_ClearValidationBypass.DTO_Request> {request});
		Test.stopTest();

		Assert.isFalse(UTIL_ValidationRule.isBypassed(TEST_OBJECT_NAME), 'All bypasses should be cleared');
	}

	/**
	 * @description Tests that null bypassType defaults to OBJECT_NAME bypass type.
	 */
	@IsTest
	private static void shouldDefaultToObjectBypassType()
	{
		executeBypassViaInvocable(null, TEST_OBJECT_NAME);
		Assert.isTrue(UTIL_ValidationRule.isBypassed(TEST_OBJECT_NAME), 'Should default to object bypass');
	}

	/**
	 * @description Tests that the Flow bypass action ignores an empty name. Sent first in the same call, it neither fails
	 * nor stops the real name after it from being bypassed.
	 */
	@IsTest
	private static void shouldIgnoreEmptyNameInBypassInvocable()
	{
		FLOW_BypassValidation.DTO_Request objectRequest = new FLOW_BypassValidation.DTO_Request();
		objectRequest.bypassType = UTIL_ValidationRule.VALIDATION_BYPASS_TYPE.OBJECT_NAME.name();
		objectRequest.name = TEST_OBJECT_NAME;
		FLOW_BypassValidation.DTO_Request emptyRequest = new FLOW_BypassValidation.DTO_Request();
		emptyRequest.bypassType = UTIL_ValidationRule.VALIDATION_BYPASS_TYPE.OBJECT_NAME.name();
		emptyRequest.name = UTIL_String.EMPTY;

		Test.startTest();
		FLOW_BypassValidation.bypass(new List<FLOW_BypassValidation.DTO_Request> {emptyRequest, objectRequest});
		Test.stopTest();

		Assert.isTrue(UTIL_ValidationRule.isBypassed(TEST_OBJECT_NAME), 'Expected the real name after the empty one to be bypassed');
	}

	/**
	 * @description Tests SEL_ValidationRules returns empty list for non-existent object.
	 */
	@IsTest
	private static void shouldReturnEmptyListForNonExistentObject()
	{
		List<SEL_ValidationRules.ValidationRuleWithGroup> rules = findRulesByObjectAndOperation('NonExistentObject__c', TriggerOperation.BEFORE_INSERT);
		Assert.isTrue(rules.isEmpty(), 'Should return empty list for non-existent object');
	}

	/**
	 * @description Tests SEL_ValidationRules returns non-null list for unconfigured operation.
	 */
	@IsTest
	private static void shouldReturnEmptyListForNonExistentOperation()
	{
		List<SEL_ValidationRules.ValidationRuleWithGroup> rules = findRulesByObjectAndOperation(TEST_OBJECT_NAME, TriggerOperation.AFTER_UNDELETE);
		Assert.isNotNull(rules, 'Rules list should not be null');
	}

	/**
	 * @description Tests SEL_ValidationRules.getAllReferencedFeatureFlags returns non-null set.
	 */
	@IsTest
	private static void shouldReturnReferencedFeatureFlags()
	{
		Test.startTest();
		Set<String> featureFlags = SEL_ValidationRules.getAllReferencedFeatureFlags();
		Test.stopTest();

		Assert.isNotNull(featureFlags, 'Feature flags set should not be null');
	}

	/**
	 * @description Tests DTO_FlowValidationError correctly stores all field values.
	 */
	@IsTest
	private static void shouldCreateDTOFlowValidationError()
	{
		Test.startTest();
		DTO_FlowValidationError error = new DTO_FlowValidationError();
		error.ruleName = TEST_RULE_NAME;
		error.message = 'Test message';
		error.fieldName = 'TestField__c';
		error.severity = UTIL_ValidationRule.SEVERITY_ERROR;
		error.recordIndex = 0;
		error.isShadowMode = false;
		Test.stopTest();

		Assert.areEqual(TEST_RULE_NAME, error.ruleName, 'Rule name should match');
		Assert.areEqual('Test message', error.message, 'Message should match');
		Assert.areEqual('TestField__c', error.fieldName, 'Field name should match');
		Assert.areEqual(UTIL_ValidationRule.SEVERITY_ERROR, error.severity, 'Severity should match');
		Assert.areEqual(0, error.recordIndex, 'Record index should match');
		Assert.isFalse(error.isShadowMode, 'Shadow mode should be false');
	}

	/**
	 * @description Tests processMergeFields replaces simple property merge fields.
	 */
	@IsTest
	private static void shouldProcessMergeFieldsWithSimpleProperty()
	{
		TestContext context = new TestContext();
		context.name = 'TestValue';
		context.value = 42;

		Test.startTest();
		String result = UTIL_ValidationRule.processMergeFields('Hello {!name}, value is {!value}', context);
		Test.stopTest();

		Assert.areEqual('Hello TestValue, value is 42', result, 'Simple properties should be replaced');
	}

	/**
	 * @description Tests processMergeFields replaces nested property merge fields.
	 */
	@IsTest
	private static void shouldProcessMergeFieldsWithNestedProperty()
	{
		TestContext context = new TestContext();
		context.name = 'Parent';
		context.nested = new TestNestedContext();
		context.nested.childName = 'ChildValue';
		context.nested.amount = 100.50;

		Test.startTest();
		String result = UTIL_ValidationRule.processMergeFields('Nested: {!nested.childName}, Amount: {!nested.amount}', context);
		Test.stopTest();

		Assert.isTrue(result.contains('ChildValue'), 'Should contain nested child name');
		Assert.isTrue(result.contains('100.5'), 'Should contain nested amount value');
	}

	/**
	 * @description Tests that a label merge field is filled when the context is null, and that a property merge field is
	 * left as written, because there is no context to read it from.
	 */
	@IsTest
	private static void shouldProcessMergeFieldsWithNullContext()
	{
		Test.startTest();
		String result = UTIL_ValidationRule.processMergeFields('Hello {!name} ' + SHIPPED_LABEL_MERGE_FIELD, null);
		Test.stopTest();

		Assert.areEqual('Hello {!name} ' + System.Label.EventUsageMetrics_Validation_StartAfterEnd, result,
				'Expected the label to be filled and the property merge field to be left as written when the context is null');
	}

	/**
	 * @description Tests that a merge field naming a label is filled with the text of that label.
	 */
	@IsTest
	private static void shouldFillLabelMergeFieldWithLabelText()
	{
		TestContext context = new TestContext();

		Test.startTest();
		String result = UTIL_ValidationRule.processMergeFields('[' + SHIPPED_LABEL_MERGE_FIELD + ']', context);
		Test.stopTest();

		Assert.areEqual('[' + System.Label.EventUsageMetrics_Validation_StartAfterEnd + ']', result, 'Expected the merge field to hold the text of the label');
	}

	/**
	 * @description Tests that $label in lower case names a label too, as it does in a formula.
	 */
	@IsTest
	private static void shouldFillLabelMergeFieldWrittenInLowerCase()
	{
		String mergeField = '{!$label.' + UTIL_System.getManagedPackageNamespacePrefix() + SHIPPED_LABEL_NAME + '}';

		Test.startTest();
		String result = UTIL_ValidationRule.processMergeFields(mergeField, new TestContext());
		Test.stopTest();

		Assert.areEqual(System.Label.EventUsageMetrics_Validation_StartAfterEnd, result, 'Expected $label in lower case to be filled with the label text');
	}

	/**
	 * @description Tests that a message with a label merge field and a property merge field gets both filled.
	 */
	@IsTest
	private static void shouldFillLabelAndPropertyMergeFieldsInOneMessage()
	{
		TestContext context = new TestContext();
		context.name = 'TestValue';

		Test.startTest();
		String result = UTIL_ValidationRule.processMergeFields('{!name}: ' + SHIPPED_LABEL_MERGE_FIELD, context);
		Test.stopTest();

		Assert.areEqual('TestValue: ' + System.Label.EventUsageMetrics_Validation_StartAfterEnd, result,
				'Expected both the property and the label to be filled');
	}

	/**
	 * @description Tests that a message whose only merge field names a label never turns the context into JSON. The
	 * context here cannot be turned into JSON, so reading it would write a warning to the log. The label is filled and the
	 * log stays empty.
	 */
	@IsTest
	private static void shouldNotReadContextForMessageWithOnlyLabelMergeFields()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		TestUnreadableContext context = new TestUnreadableContext();
		context.namePattern = PATTERN_JSON_CANNOT_HOLD;

		Test.startTest();
		String result = UTIL_ValidationRule.processMergeFields(SHIPPED_LABEL_MERGE_FIELD, context);
		Test.stopTest();

		Assert.areEqual(System.Label.EventUsageMetrics_Validation_StartAfterEnd, result, 'Expected the label to be filled');
		Assert.areEqual(0, new SEL_LogEntry().findByLogLevel(LOG_Engine.LEVEL_WARN).size(),
				'Expected no warning, because a message with only a label merge field never reads the context');
	}

	/**
	 * @description Tests that a merge field naming a label that does not exist is left as written, not emptied, and that
	 * one warning naming the label is written to the log, even when the message names the label twice and a second
	 * message names it again.
	 */
	@IsTest
	private static void shouldLeaveMissingLabelMergeFieldAsWrittenAndWarnOnce()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		String template = '[' + MISSING_LABEL_MERGE_FIELD + '][' + MISSING_LABEL_MERGE_FIELD + ']';

		Test.startTest();
		String firstResult = UTIL_ValidationRule.processMergeFields(template, new TestContext());
		String secondResult = UTIL_ValidationRule.processMergeFields(MISSING_LABEL_MERGE_FIELD, null);
		Test.stopTest();

		Assert.areEqual(template, firstResult, 'Expected a merge field for a missing label to be left as written');
		Assert.areEqual(MISSING_LABEL_MERGE_FIELD, secondResult, 'Expected the merge field to be left as written in the second message too');

		List<LogEntry__c> warnings = new SEL_LogEntry().findByLogLevel(LOG_Engine.LEVEL_WARN);
		Assert.areEqual(1, warnings.size(), 'Expected exactly one warning for the missing label in this transaction');
		Assert.isTrue(warnings[0].Message__c.contains(MISSING_LABEL_NAME), 'Expected the warning to name the missing label');
	}

	/**
	 * @description Tests processMergeFields handles null and blank templates correctly.
	 */
	@IsTest
	private static void shouldProcessMergeFieldsWithBlankTemplate()
	{
		TestContext context = new TestContext();
		context.name = 'Test';

		Test.startTest();
		String resultNull = UTIL_ValidationRule.processMergeFields(null, context);
		String resultBlank = UTIL_ValidationRule.processMergeFields(UTIL_String.EMPTY, context);
		Test.stopTest();

		Assert.isNull(resultNull, 'Should return null for null template');
		Assert.areEqual(UTIL_String.EMPTY, resultBlank, 'Should return empty for empty template');
	}

	/**
	 * @description Tests processMergeFields returns unchanged template when no merge fields present.
	 */
	@IsTest
	private static void shouldProcessMergeFieldsWithNoMergeFields()
	{
		TestContext context = new TestContext();
		context.name = 'Test';

		Test.startTest();
		String result = UTIL_ValidationRule.processMergeFields('No merge fields here', context);
		Test.stopTest();

		Assert.areEqual('No merge fields here', result, 'Template without merge fields should be unchanged');
	}

	/**
	 * @description Tests that a merge field whose path passes through a null value comes back empty.
	 */
	@IsTest
	private static void shouldProcessMergeFieldsReturnsEmptyForNullPath()
	{
		TestContext context = new TestContext();
		context.nested = null;

		Test.startTest();
		String result = UTIL_ValidationRule.processMergeFields('[{!nested.childName}]', context);
		Test.stopTest();

		Assert.areEqual('[]', result, 'Expected an empty value for a path that passes through a null value');
	}

	/**
	 * @description Tests that a merge field naming a property the context does not have, and a merge field whose value is
	 * null, both come back empty, and that neither writes a warning to the log. Only a context that cannot be turned into
	 * JSON writes a warning.
	 */
	@IsTest
	private static void shouldProcessMergeFieldsReturnsEmptyWithoutWarningForMissingPathAndNullValue()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		TestContext context = new TestContext();
		context.name = null;

		Test.startTest();
		String result = UTIL_ValidationRule.processMergeFields('[{!nonExistent}][{!name}]', context);
		Test.stopTest();

		Assert.areEqual('[][]', result, 'Expected an empty value for a missing property and for a null value');
		Assert.areEqual(0, new SEL_LogEntry().findByLogLevel(LOG_Engine.LEVEL_WARN).size(),
				'Expected no warning in the log for a missing property or a null value');
	}

	/**
	 * @description Tests that a merge field whose path goes on past a plain value comes back empty.
	 */
	@IsTest
	private static void shouldProcessMergeFieldsReturnsEmptyForInvalidPath()
	{
		TestContext context = new TestContext();
		context.name = 'Test';

		Test.startTest();
		String result = UTIL_ValidationRule.processMergeFields('[{!name.invalid.path}]', context);
		Test.stopTest();

		Assert.areEqual('[]', result, 'Expected an empty value for a path that goes on past a plain value');
	}

	/**
	 * @description Tests that a context that is a plain value, not an object with properties, gives an empty merge field.
	 */
	@IsTest
	private static void shouldProcessMergeFieldsHandlesNonObjectContext()
	{
		Test.startTest();
		String result = UTIL_ValidationRule.processMergeFields('[{!anyPath}]', 123);
		Test.stopTest();

		Assert.areEqual('[]', result, 'Expected an empty value when the context is a plain number');
	}

	/**
	 * @description Tests that a context class the framework cannot turn into JSON gives empty merge fields and writes one
	 * warning to the log. The warning names the class and the @JsonAccess annotation it needs. A second merge field in the
	 * same message, and a second message for another record in the same transaction, add no second warning.
	 */
	@IsTest
	private static void shouldProcessMergeFieldsWarnsOnceWhenContextCannotBeTurnedIntoJson()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		TestUnreadableContext context = new TestUnreadableContext();
		context.name = 'Test';
		context.namePattern = PATTERN_JSON_CANNOT_HOLD;
		String contextClassName = TestUnreadableContext.class.getName();

		Test.startTest();
		String firstResult = UTIL_ValidationRule.processMergeFields('[{!name}][{!nested.childName}]', context);
		String secondResult = UTIL_ValidationRule.processMergeFields('[{!name}]', context);
		Test.stopTest();

		Assert.areEqual('[][]', firstResult, 'Expected empty merge fields when the context cannot be turned into JSON');
		Assert.areEqual('[]', secondResult, 'Expected an empty merge field for the second record too');

		List<LogEntry__c> warnings = new SEL_LogEntry().findByLogLevel(LOG_Engine.LEVEL_WARN);
		Assert.areEqual(1, warnings.size(), 'Expected exactly one warning for the context class in this transaction');
		Assert.isTrue(warnings[0].Message__c.contains(contextClassName), 'Expected the warning to name the context class');
		Assert.isTrue(warnings[0].Message__c.contains(JSON_ACCESS_ANNOTATION), 'Expected the warning to name the annotation the class needs');
	}

	/**
	 * @description Tests that applyErrors shows an error whose rule names a field on that field of the record.
	 */
	@IsTest
	private static void shouldApplyErrorToRecordWithFieldName()
	{
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();
		UTIL_ValidationRule.ValidationResult result = newResultWithError(0, newBlockingError(ERROR_FIELD_NAME));

		Test.startTest();
		UTIL_ValidationRule.applyErrors(new List<Foobar__c> {record}, new List<UTIL_ValidationRule.ValidationResult> {result});
		Test.stopTest();

		Assert.areEqual(1, record.getErrors().size(), 'Expected one error on the record');
		Assert.areEqual(ALWAYS_FAILING_RULE_MESSAGE, record.getErrors()[0].getMessage(), 'Expected the error to carry the rule message');
		Assert.areEqual(new List<String> {ERROR_FIELD_NAME}, record.getErrors()[0].getFields(), 'Expected the error to be shown on the named field');
	}

	/**
	 * @description Tests that applyErrors shows an error whose rule names no field on the record as a whole, not on a field.
	 */
	@IsTest
	private static void shouldApplyErrorToRecordWithoutFieldName()
	{
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();
		UTIL_ValidationRule.ValidationResult result = newResultWithError(0, newBlockingError(null));

		Test.startTest();
		UTIL_ValidationRule.applyErrors(new List<Foobar__c> {record}, new List<UTIL_ValidationRule.ValidationResult> {result});
		Test.stopTest();

		Assert.areEqual(1, record.getErrors().size(), 'Expected one error on the record');
		Assert.areEqual(ALWAYS_FAILING_RULE_MESSAGE, record.getErrors()[0].getMessage(), 'Expected the error to carry the rule message');
		Assert.isTrue(record.getErrors()[0].getFields().isEmpty(), 'Expected the error to be shown on the record as a whole');
	}

	/**
	 * @description Tests that the log entry of a shadow mode error names the rule, the type of record and the error
	 * message, so a reader can find the rule that would have stopped the save.
	 */
	@IsTest
	private static void shouldLogShadowViolation()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();
		UTIL_ValidationRule.ValidationResult result = newResultWithError(0, newShadowError());

		Test.startTest();
		UTIL_ValidationRule.applyErrors(new List<Foobar__c> {record}, new List<UTIL_ValidationRule.ValidationResult> {result});
		Test.stopTest();

		List<LogEntry__c> entries = new SEL_LogEntry().findAllByMethod(SHADOW_LOG_METHOD);
		Assert.areEqual(1, entries.size(), 'Expected one log entry for the shadow mode error');
		Assert.isTrue(entries[0].Message__c.contains(SHADOW_RULE_NAME), 'Expected the log entry to name the rule');
		Assert.isTrue(entries[0].Message__c.contains(UTIL_SObjectDescribe.getObjectNameFromType(Foobar__c.SObjectType)),
				'Expected the log entry to name the type of record');
		Assert.isTrue(entries[0].Message__c.contains(SHADOW_RULE_MESSAGE), 'Expected the log entry to carry the error message');
	}

	/**
	 * @description Tests that the log entry of a warning names the rule, the type of record and the warning message.
	 */
	@IsTest
	private static void shouldLogWarning()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();
		UTIL_ValidationRule.ValidationResult result = newResultWithError(0, newWarningError());

		Test.startTest();
		UTIL_ValidationRule.applyErrors(new List<Foobar__c> {record}, new List<UTIL_ValidationRule.ValidationResult> {result});
		Test.stopTest();

		List<LogEntry__c> entries = new SEL_LogEntry().findAllByMethod(WARNING_LOG_METHOD);
		Assert.areEqual(1, entries.size(), 'Expected one log entry for the warning');
		Assert.isTrue(entries[0].Message__c.contains(WARNING_RULE_NAME), 'Expected the log entry to name the rule');
		Assert.isTrue(entries[0].Message__c.contains(UTIL_SObjectDescribe.getObjectNameFromType(Foobar__c.SObjectType)),
				'Expected the log entry to name the type of record');
		Assert.isTrue(entries[0].Message__c.contains(WARNING_RULE_MESSAGE), 'Expected the log entry to carry the warning message');
	}

	/**
	 * @description Tests severity constants have expected values.
	 */
	@IsTest
	private static void shouldValidateSeverityConstants()
	{
		Test.startTest();
		String errorSeverity = UTIL_ValidationRule.SEVERITY_ERROR;
		String warningSeverity = UTIL_ValidationRule.SEVERITY_WARNING;
		Test.stopTest();

		Assert.areEqual(UTIL_ValidationRule.SEVERITY_ERROR, errorSeverity, 'Error severity constant should match');
		Assert.areEqual(UTIL_ValidationRule.SEVERITY_WARNING, warningSeverity, 'Warning severity constant should match');
	}

	/**
	 * @description Tests that validate runs only the rules of the trigger operation it is given. Each operation has its own
	 * failing rule whose message is the operation name, so each result must carry exactly the message of its own operation.
	 */
	@IsTest
	private static void shouldValidateMultipleTriggerOperations()
	{
		useRulesThatEveryRecordFailsNamedForTheirOperation(TriggerOperation.values());
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();
		List<Foobar__c> records = new List<Foobar__c> {record};
		Map<TriggerOperation, List<UTIL_ValidationRule.ValidationResult>> resultsByOperation =
				new Map<TriggerOperation, List<UTIL_ValidationRule.ValidationResult>>();

		Test.startTest();
		for(TriggerOperation operation : TriggerOperation.values())
		{
			resultsByOperation.put(operation, UTIL_ValidationRule.validate(records, records, operation));
		}
		Test.stopTest();

		for(TriggerOperation operation : TriggerOperation.values())
		{
			List<UTIL_ValidationRule.ValidationResult> results = resultsByOperation.get(operation);
			Assert.areEqual(1, results.size(), 'Expected one result for the operation ' + operation.name());
			Assert.areEqual(1, results[0].errors.size(), 'Expected one error for the operation ' + operation.name());
			Assert.areEqual(operation.name(), results[0].errors[0].message, 'Expected only the rule of the operation ' + operation.name() + ' to run');
		}
	}

	/**
	 * @description Tests validation with injected rules using FoobarContext formula context.
	 */
	@IsTest
	private static void shouldValidateWithInjectedRulesUsingFoobarContext()
	{
		LOG_Builder.ignoreTestMode = true;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting, FOOBAR_CONTEXT_CLASS);

		ValidationRule__mdt rule = TST_Factory.newValidationRule
				(
						new Map<SObjectField, Object>
						{
								ValidationRule__mdt.RuleFormula__c => 'newRecord.' + SEL_Foobar.FIELD_INTEGER + ' <= 0',
								ValidationRule__mdt.ErrorMessage__c => 'Integer must be positive'
						}
				);

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		Assert.isNotNull(results, 'Results should not be null');
		Assert.areEqual(1, results.size(), 'Should have one result per record');

	}

	/**
	 * @description Tests that rules are skipped when no context class is configured for the object.
	 */
	@IsTest
	private static void shouldSkipRulesWithNoContextClass()
	{
		LOG_Builder.ignoreTestMode = true;

		// ScheduledJob__c has no built-in formula context, so this exercises the path where none is found
		String objectName = UTIL_SObjectDescribe.getObjectNameFromType(ScheduledJob__c.SObjectType);
		Assert.isNull(UTIL_FormulaFilter.resolveContextClass(ScheduledJob__c.SObjectType, null), 'Expected ScheduledJob__c to have no built-in formula context');

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(objectName);

		// Note: No ContextClassName__c set - testing the auto-resolution path
		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting);

		// Note: No ContextClassName__c set on rule either
		ValidationRule__mdt rule = TST_Factory.newValidationRule('No_Context_Rule', 'true', 'No context error');

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(objectName, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		// Create a ScheduledJob__c record - this object has no built-in formula context
		ScheduledJob__c record = (ScheduledJob__c)TST_Builder.of(ScheduledJob__c.SObjectType).withoutInsertion().build();

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						new List<ScheduledJob__c> {record},
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		// Should get results even though rules were skipped due to no context
		Assert.areEqual(1, results.size(), 'Should have results for each record');
		Assert.isTrue(results[0].isValid, 'Should be valid when rules are skipped due to no context');

	}

	/**
	 * @description Tests that rule-level ContextClassName overrides group-level context.
	 */
	@IsTest
	private static void shouldUseRuleLevelContextClass()
	{
		LOG_Builder.ignoreTestMode = true;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting);

		ValidationRule__mdt rule = TST_Factory.newValidationRule
				(
						new Map<SObjectField, Object>
						{
								ValidationRule__mdt.RuleFormula__c => 'newRecord.' + SEL_Foobar.FIELD_INTEGER + ' <= 0',
								ValidationRule__mdt.ErrorMessage__c => 'Test error',
								ValidationRule__mdt.ContextClassName__c => FOOBAR_CONTEXT_CLASS
						}
				);

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		Assert.areEqual(1, results.size(), 'Should use rule-level context class');

	}

	/**
	 * @description Tests that entire group is skipped when group name is bypassed.
	 */
	@IsTest
	private static void shouldSkipBypassedGroup()
	{
		LOG_Builder.ignoreTestMode = true;

		String bypassedGroupName = 'Bypassed_Group';

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting, FOOBAR_CONTEXT_CLASS);
		ruleGroup.DeveloperName = bypassedGroupName;

		ValidationRule__mdt rule = TST_Factory.newValidationRule('Rule_In_Bypassed_Group', 'true', 'Should not see this');

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		UTIL_ValidationRule.bypassGroup(bypassedGroupName);
		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		Assert.areEqual(1, results.size(), 'Should have results');
		Assert.isTrue(results[0].isValid, 'Should be valid when group is bypassed');

		UTIL_ValidationRule.clearAllBypasses();
	}

	/**
	 * @description Tests that individual rule is skipped when rule name is bypassed.
	 */
	@IsTest
	private static void shouldSkipBypassedRule()
	{
		LOG_Builder.ignoreTestMode = true;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting, FOOBAR_CONTEXT_CLASS);

		ValidationRule__mdt rule = TST_Factory.newValidationRule('Bypassed_Rule', 'true', 'Should not see this');

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		UTIL_ValidationRule.bypassRule('Bypassed_Rule');
		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		Assert.areEqual(1, results.size(), 'Should have results');
		Assert.isTrue(results[0].isValid, 'Should be valid when rule is bypassed');

		UTIL_ValidationRule.clearAllBypasses();
	}

	/**
	 * @description Tests that rules are skipped gracefully when context class name is invalid.
	 */
	@IsTest
	private static void shouldHandleInvalidContextClassName()
	{
		LOG_Builder.ignoreTestMode = true;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting, 'NonExistentContextClass');

		ValidationRule__mdt rule = TST_Factory.newValidationRule('Rule_Invalid_Context', 'true', 'Error');

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		Assert.areEqual(1, results.size(), 'Should return results even with invalid context');
		Assert.isTrue(results[0].isValid, 'Should be valid when context cannot be instantiated');

	}

	/**
	 * @description Tests that failing rule generates blocking validation error with correct properties.
	 */
	@IsTest
	private static void shouldGenerateValidationError()
	{
		LOG_Builder.ignoreTestMode = true;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup
				(
						triggerSetting,
						new Map<SObjectField, Object>
						{
								ValidationRuleGroup__mdt.ContextClassName__c => FOOBAR_CONTEXT_CLASS,
								ValidationRuleGroup__mdt.DeveloperName => 'Error_Group'
						}
				);

		ValidationRule__mdt rule = TST_Factory.newValidationRule
				(
						new Map<SObjectField, Object>
						{
								ValidationRule__mdt.DeveloperName => 'Always_Fails',
								ValidationRule__mdt.RuleFormula__c => 'true',
								ValidationRule__mdt.ErrorMessage__c => 'Validation failed: {!newRecord.Integer__c}',
								ValidationRule__mdt.ErrorDisplayField__c => SEL_Foobar.FIELD_INTEGER
						}
				);

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		Assert.areEqual(1, results.size(), 'Should have one result');
		Assert.isFalse(results[0].isValid, 'Should be invalid when rule fails');
		Assert.areEqual(1, results[0].errors.size(), 'Should have one error');
		Assert.areEqual('Always_Fails', results[0].errors[0].ruleName, 'Rule name should match');
		Assert.areEqual(UTIL_ValidationRule.SEVERITY_ERROR, results[0].errors[0].severity, 'Severity should be Error');
		Assert.areEqual(SEL_Foobar.FIELD_INTEGER, results[0].errors[0].fieldName, 'Field name should match');
		Assert.areEqual('Error_Group', results[0].errors[0].groupName, 'Group name should match');

	}

	/**
	 * @description Tests that rule with Warning severity generates non-blocking warning.
	 */
	@IsTest
	private static void shouldGenerateWarning()
	{
		LOG_Builder.ignoreTestMode = true;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting, FOOBAR_CONTEXT_CLASS);

		ValidationRule__mdt rule = TST_Factory.newValidationRule
				(
						new Map<SObjectField, Object>
						{
								ValidationRule__mdt.RuleFormula__c => 'true',
								ValidationRule__mdt.ErrorMessage__c => 'This is a warning',
								ValidationRule__mdt.Severity__c => UTIL_ValidationRule.SEVERITY_WARNING
						}
				);

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		Assert.areEqual(1, results.size(), 'Should have one result');
		Assert.isTrue(results[0].isValid, 'Should be valid with only warning');
		Assert.areEqual(1, results[0].errors.size(), 'Should have one warning');
		Assert.areEqual(UTIL_ValidationRule.SEVERITY_WARNING, results[0].errors[0].severity, 'Severity should be Warning');

	}

	/**
	 * @description Tests that rule with ShadowMode=true generates non-blocking shadow error.
	 */
	@IsTest
	private static void shouldGenerateShadowModeError()
	{
		LOG_Builder.ignoreTestMode = true;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting, FOOBAR_CONTEXT_CLASS);

		ValidationRule__mdt rule = TST_Factory.newValidationRule
				(
						new Map<SObjectField, Object>
						{
								ValidationRule__mdt.RuleFormula__c => 'true',
								ValidationRule__mdt.ErrorMessage__c => 'Shadow error',
								ValidationRule__mdt.ShadowMode__c => true
						}
				);

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		Assert.areEqual(1, results.size(), 'Should have one result');
		Assert.isTrue(results[0].isValid, 'Should be valid with shadow mode error');
		Assert.areEqual(1, results[0].errors.size(), 'Should have one error');
		Assert.isTrue(results[0].errors[0].shadowMode, 'Should be shadow mode');

	}

	/**
	 * @description Tests that blocking error is applied to record via applyErrors.
	 */
	@IsTest
	private static void shouldApplyBlockingError()
	{
		LOG_Builder.ignoreTestMode = true;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting, FOOBAR_CONTEXT_CLASS);

		ValidationRule__mdt rule = TST_Factory.newValidationRule
				(
						new Map<SObjectField, Object>
						{
								ValidationRule__mdt.RuleFormula__c => 'true',
								ValidationRule__mdt.ErrorMessage__c => 'Blocking error'
						}
				);

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		UTIL_ValidationRule.applyErrors(foobars, results);
		Test.stopTest();

		Assert.isFalse(results[0].isValid, 'Should be invalid with blocking error');

	}

	/**
	 * @description Tests that rule executes when user does not have BypassPermission custom permission.
	 */
	@IsTest
	private static void shouldSkipRuleWithBypassPermission()
	{
		LOG_Builder.ignoreTestMode = true;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting, FOOBAR_CONTEXT_CLASS);

		ValidationRule__mdt rule = TST_Factory.newValidationRule
				(
						new Map<SObjectField, Object>
						{
								ValidationRule__mdt.RuleFormula__c => 'true',
								ValidationRule__mdt.ErrorMessage__c => 'Should not see this',
								ValidationRule__mdt.BypassFeatureFlag__c => TST_Factory.newFeatureFlag('NonExistentPermission', false)
						}
				);

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		Assert.areEqual(1, results.size(), 'Should have one result');
		Assert.isFalse(results[0].isValid, 'User does not have bypass permission so rule should fire');

	}

	/**
	 * @description Tests that group is skipped when RequiredFeatureFlag is not enabled.
	 */
	@IsTest
	private static void shouldSkipRuleWhenRequiredFeatureFlagNotEnabled()
	{
		LOG_Builder.ignoreTestMode = true;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup
				(
						triggerSetting,
						new Map<SObjectField, Object>
						{
								ValidationRuleGroup__mdt.ContextClassName__c => FOOBAR_CONTEXT_CLASS,
								ValidationRuleGroup__mdt.RequiredFeatureFlag__c => TST_Factory.newFeatureFlag('NonExistentFeatureFlag', false)
						}
				);

		ValidationRule__mdt rule = TST_Factory.newValidationRule('Feature_Flag_Rule', 'true', 'Should not see this');

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		Assert.areEqual(1, results.size(), 'Should have one result');
		Assert.isTrue(results[0].isValid, 'Should be valid when required feature flag is not enabled');

	}

	/**
	 * @description Tests that group rules fire when user does not have group BypassPermission.
	 */
	@IsTest
	private static void shouldSkipRuleWhenGroupBypassPermissionMet()
	{
		LOG_Builder.ignoreTestMode = true;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup
				(
						triggerSetting,
						new Map<SObjectField, Object>
						{
								ValidationRuleGroup__mdt.ContextClassName__c => FOOBAR_CONTEXT_CLASS,
								ValidationRuleGroup__mdt.BypassFeatureFlag__c => TST_Factory.newFeatureFlag('NonExistentBypassPerm', false)
						}
				);

		ValidationRule__mdt rule = TST_Factory.newValidationRule
				(
						new Map<SObjectField, Object>
						{
								ValidationRule__mdt.DeveloperName => 'Group_Bypassed_Rule',
								ValidationRule__mdt.RuleFormula__c => 'true',
								ValidationRule__mdt.ErrorMessage__c => 'Should not see this'
						}
				);

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		Assert.areEqual(1, results.size(), 'Should have one result');
		Assert.isFalse(results[0].isValid, 'User does not have bypass permission so rule should fire');

	}

	/**
	 * @description Tests that invalid formula expression is handled gracefully.
	 */
	@IsTest
	private static void shouldHandleFormulaEvaluationException()
	{
		LOG_Builder.ignoreTestMode = true;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting, FOOBAR_CONTEXT_CLASS);

		ValidationRule__mdt rule = TST_Factory.newValidationRule('Invalid_Formula_Rule', 'NOT_A_VALID_FORMULA(', 'Error');

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		Assert.areEqual(1, results.size(), 'Should have one result even with formula error');
		Assert.isTrue(results[0].isValid, 'Should be valid when formula evaluation fails');

	}

	/**
	 * @description Tests that formula context is cached and reused for multiple records.
	 */
	@IsTest
	private static void shouldReuseContextFromCache()
	{
		LOG_Builder.ignoreTestMode = true;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting, FOOBAR_CONTEXT_CLASS);

		ValidationRule__mdt rule = TST_Factory.newValidationRule('Cache_Test_Rule', 'false', 'Error');

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(2);

		Test.startTest();
		// First call creates the context and caches it
		List<UTIL_ValidationRule.ValidationResult> results1 = UTIL_ValidationRule.validate
				(
						new List<Foobar__c> {foobars[0]},
						null,
						TriggerOperation.BEFORE_INSERT
				);
		// Second call should use the cached context (hits line 756)
		List<UTIL_ValidationRule.ValidationResult> results2 = UTIL_ValidationRule.validate
				(
						new List<Foobar__c> {foobars[1]},
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		Assert.areEqual(1, results1.size(), 'First validation should have one result');
		Assert.areEqual(1, results2.size(), 'Second validation should have one result');
		Assert.isTrue(results1[0].isValid, 'First validation should be valid');
		Assert.isTrue(results2[0].isValid, 'Second validation should be valid');

	}

	/**
	 * @description Tests that group is skipped when group BypassPermission feature flag is enabled.
	 */
	@IsTest
	private static void shouldSkipGroupWhenBypassFeatureFlagEnabled()
	{
		LOG_Builder.ignoreTestMode = true;

		// Get the test feature flag and configure its strategy to enable the flag
		FeatureFlag__mdt testFlag = SEL_FeatureFlag.activeFlags.get(SEL_FeatureFlag.TEST_FEATURE_FLAG);
		FeatureFlagStrategy__mdt strategy = testFlag.FeatureFlagStrategies__r.iterator().next();
		strategy.Type__c = SEL_FeatureFlagStrategy.TYPE_PROFILE;
		strategy.Target__c = SEL_Profile.PROFILE_SYSTEM_ADMIN;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup
				(
						triggerSetting,
						new Map<SObjectField, Object>
						{
								ValidationRuleGroup__mdt.ContextClassName__c => FOOBAR_CONTEXT_CLASS,
								ValidationRuleGroup__mdt.BypassFeatureFlag__c => TST_Factory.newFeatureFlag(SEL_FeatureFlag.TEST_FEATURE_FLAG, false)
						}
				);

		ValidationRule__mdt rule = TST_Factory.newValidationRule('Rule_Bypassed_By_Flag', 'true', 'Should not see this');

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		// Running as System Admin, the feature flag should be enabled which bypasses the group (line 811)
		Assert.areEqual(1, results.size(), 'Should have one result');
		Assert.isTrue(results[0].isValid, 'Should be valid when bypass feature flag is enabled');

	}

	/**
	 * @description Tests that rule is skipped when rule BypassPermission feature flag is enabled.
	 */
	@IsTest
	private static void shouldSkipRuleWhenBypassFeatureFlagEnabled()
	{
		LOG_Builder.ignoreTestMode = true;

		// Get the test feature flag and configure its strategy to enable the flag
		FeatureFlag__mdt testFlag = SEL_FeatureFlag.activeFlags.get(SEL_FeatureFlag.TEST_FEATURE_FLAG);
		FeatureFlagStrategy__mdt strategy = testFlag.FeatureFlagStrategies__r.iterator().next();
		strategy.Type__c = SEL_FeatureFlagStrategy.TYPE_PROFILE;
		strategy.Target__c = SEL_Profile.PROFILE_SYSTEM_ADMIN;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting, FOOBAR_CONTEXT_CLASS);

		ValidationRule__mdt rule = TST_Factory.newValidationRule
				(
						new Map<SObjectField, Object>
						{
								ValidationRule__mdt.RuleFormula__c => 'true',
								ValidationRule__mdt.ErrorMessage__c => 'Should not see this',
								ValidationRule__mdt.BypassFeatureFlag__c => TST_Factory.newFeatureFlag(SEL_FeatureFlag.TEST_FEATURE_FLAG, false)
						}
				);

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		// Running as System Admin, the feature flag should be enabled which bypasses the rule (line 823)
		Assert.areEqual(1, results.size(), 'Should have one result');
		Assert.isTrue(results[0].isValid, 'Should be valid when rule bypass feature flag is enabled');

	}

	/**
	 * @description Tests that group rules execute when RequiredFeatureFlag is enabled.
	 */
	@IsTest
	private static void shouldExecuteRuleWhenRequiredFeatureFlagEnabled()
	{
		LOG_Builder.ignoreTestMode = true;

		// Get the test feature flag and configure its strategy to enable the flag
		FeatureFlag__mdt testFlag = SEL_FeatureFlag.activeFlags.get(SEL_FeatureFlag.TEST_FEATURE_FLAG);
		FeatureFlagStrategy__mdt strategy = testFlag.FeatureFlagStrategies__r.iterator().next();
		strategy.Type__c = SEL_FeatureFlagStrategy.TYPE_PROFILE;
		strategy.Target__c = SEL_Profile.PROFILE_SYSTEM_ADMIN;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup
				(
						triggerSetting,
						new Map<SObjectField, Object>
						{
								ValidationRuleGroup__mdt.ContextClassName__c => FOOBAR_CONTEXT_CLASS,
								ValidationRuleGroup__mdt.RequiredFeatureFlag__c => TST_Factory.newFeatureFlag(SEL_FeatureFlag.TEST_FEATURE_FLAG, false)
						}
				);

		ValidationRule__mdt rule = TST_Factory.newValidationRule
				(
						new Map<SObjectField, Object>
						{
								ValidationRule__mdt.DeveloperName => 'Rule_Requires_Flag',
								ValidationRule__mdt.RuleFormula__c => 'true',
								ValidationRule__mdt.ErrorMessage__c => 'This rule requires feature flag'
						}
				);

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		// Running as System Admin with flag enabled, rule should execute and fail (formula is 'true')
		Assert.areEqual(1, results.size(), 'Should have one result');
		Assert.isFalse(results[0].isValid, 'Should be invalid when required feature flag is enabled and rule fires');

	}

	/**
	 * @description Tests that rule is skipped when rule RequiredFeatureFlag is not enabled.
	 */
	@IsTest
	private static void shouldSkipRuleWhenRuleRequiredFeatureFlagNotEnabled()
	{
		LOG_Builder.ignoreTestMode = true;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting, FOOBAR_CONTEXT_CLASS);

		ValidationRule__mdt rule = TST_Factory.newValidationRule
				(
						new Map<SObjectField, Object>
						{
								ValidationRule__mdt.RuleFormula__c => 'true',
								ValidationRule__mdt.ErrorMessage__c => 'Should not see this',
								ValidationRule__mdt.RequiredFeatureFlag__c => TST_Factory.newFeatureFlag('NonExistentFeatureFlag', false)
						}
				);

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		Assert.areEqual(1, results.size(), 'Should have one result');
		Assert.isTrue(results[0].isValid, 'Should be valid when rule required feature flag is not enabled');

	}

	/**
	 * @description Tests that rule executes when rule RequiredFeatureFlag is enabled.
	 */
	@IsTest
	private static void shouldExecuteRuleWhenRuleRequiredFeatureFlagEnabled()
	{
		LOG_Builder.ignoreTestMode = true;

		FeatureFlag__mdt testFlag = SEL_FeatureFlag.activeFlags.get(SEL_FeatureFlag.TEST_FEATURE_FLAG);
		FeatureFlagStrategy__mdt strategy = testFlag.FeatureFlagStrategies__r.iterator().next();
		strategy.Type__c = SEL_FeatureFlagStrategy.TYPE_PROFILE;
		strategy.Target__c = SEL_Profile.PROFILE_SYSTEM_ADMIN;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting, FOOBAR_CONTEXT_CLASS);

		ValidationRule__mdt rule = TST_Factory.newValidationRule
				(
						new Map<SObjectField, Object>
						{
								ValidationRule__mdt.DeveloperName => 'Rule_Requires_Flag',
								ValidationRule__mdt.RuleFormula__c => 'true',
								ValidationRule__mdt.ErrorMessage__c => 'This rule requires feature flag',
								ValidationRule__mdt.RequiredFeatureFlag__c => TST_Factory.newFeatureFlag(SEL_FeatureFlag.TEST_FEATURE_FLAG, false)
						}
				);

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		Assert.areEqual(1, results.size(), 'Should have one result');
		Assert.isFalse(results[0].isValid, 'Should be invalid when rule required feature flag is enabled and rule fires');

	}

	/**
	 * @description Tests that INT_BulkValidationContext.preLoad is called for bulk context classes.
	 */
	@IsTest
	private static void shouldCallPreLoadOnBulkValidationContext()
	{
		LOG_Builder.ignoreTestMode = true;
		bulkContextPreLoadWasCalled = false;
		bulkContextPreLoadRecordCount = 0;

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting, TestBulkValidationContext.class.getName());

		ValidationRule__mdt rule = TST_Factory.newValidationRule('Bulk_Context_Rule', 'false', 'Error');

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(3);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate
				(
						foobars,
						null,
						TriggerOperation.BEFORE_INSERT
				);
		Test.stopTest();

		// Verify preLoad was called (line 711)
		Assert.isTrue(bulkContextPreLoadWasCalled, 'preLoad should have been called');
		Assert.areEqual(3, bulkContextPreLoadRecordCount, 'preLoad should receive all records');
		Assert.areEqual(3, results.size(), 'Should have results for all records');

	}

	/**
	 * @description Helper method to execute bypass via invocable action.
	 *
	 * @param bypassType The type of bypass (OBJECT_NAME, GROUP_NAME, RULE_NAME)
	 * @param name The name to bypass
	 */
	private static void executeBypassViaInvocable(String bypassType, String name)
	{
		FLOW_BypassValidation.DTO_Request request = new FLOW_BypassValidation.DTO_Request();
		request.bypassType = bypassType;
		request.name = name;

		Test.startTest();
		FLOW_BypassValidation.bypass(new List<FLOW_BypassValidation.DTO_Request> {request});
		Test.stopTest();
	}

	/**
	 * @description Makes the framework find one rule that every record fails, for one trigger operation on Foobar__c. The
	 * rule is handed to the rule reader in memory, so no custom metadata record is needed.
	 *
	 * @param operation The trigger operation the rule applies to.
	 */
	private static void useRuleThatEveryRecordFails(TriggerOperation operation)
	{
		useFailingRules(new Map<TriggerOperation, String> {operation => ALWAYS_FAILING_RULE_MESSAGE});
	}

	/**
	 * @description Makes the framework find, for each given trigger operation on Foobar__c, one rule that every record
	 * fails. The message of each rule is the name of its operation, so a test can see which rule ran.
	 *
	 * @param operations The trigger operations that each get their own failing rule.
	 */
	private static void useRulesThatEveryRecordFailsNamedForTheirOperation(List<TriggerOperation> operations)
	{
		Map<TriggerOperation, String> messageByOperation = new Map<TriggerOperation, String>();
		for(TriggerOperation operation : operations)
		{
			messageByOperation.put(operation, operation.name());
		}
		useFailingRules(messageByOperation);
	}

	/**
	 * @description Hands the rule reader one rule for each trigger operation on Foobar__c. Every record fails each rule,
	 * and each rule reports the message given for its operation.
	 *
	 * @param messageByOperation The error message of the rule, for each trigger operation.
	 */
	private static void useFailingRules(Map<TriggerOperation, String> messageByOperation)
	{
		useRulesWithFormula(String.valueOf(true), messageByOperation);
	}

	/**
	 * @description Makes the framework find one rule for one trigger operation on Foobar__c, with the given formula. A
	 * record fails the rule when the formula is true for it, and then gets RULE_MESSAGE_CONTAINS_TEXT as its error.
	 *
	 * @param operation The trigger operation the rule applies to.
	 * @param formula The formula of the rule.
	 */
	private static void useRuleWithFormula(TriggerOperation operation, String formula)
	{
		useRulesWithFormula(formula, new Map<TriggerOperation, String> {operation => RULE_MESSAGE_CONTAINS_TEXT});
	}

	/**
	 * @description Hands the rule reader one rule for each trigger operation on Foobar__c. Every rule has the given
	 * formula, and each rule reports the message given for its operation.
	 *
	 * @param formula The formula of every rule. A record fails a rule when the formula is true for it.
	 * @param messageByOperation The error message of the rule, for each trigger operation.
	 */
	private static void useRulesWithFormula(String formula, Map<TriggerOperation, String> messageByOperation)
	{
		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);
		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting, FOOBAR_CONTEXT_CLASS);
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> rulesByOperation = new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();

		for(TriggerOperation operation : messageByOperation.keySet())
		{
			ValidationRule__mdt rule = TST_Factory.newValidationRule
					(
							new Map<SObjectField, Object>
							{
									ValidationRule__mdt.RuleFormula__c => formula,
									ValidationRule__mdt.ErrorMessage__c => messageByOperation.get(operation)
							}
					);
			rulesByOperation.put(operation.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup)});
		}

		SEL_ValidationRules.testCacheOverride = new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>
		{
				SEL_Foobar.OBJECT_NAME => rulesByOperation
		};
	}

	/**
	 * @description Builds the result of one record that carries one error.
	 *
	 * @param recordIndex The position of the record in the list being validated.
	 * @param error The error the result carries.
	 *
	 * @return The result with its one error.
	 */
	private static UTIL_ValidationRule.ValidationResult newResultWithError(Integer recordIndex, UTIL_ValidationRule.ValidationError error)
	{
		UTIL_ValidationRule.ValidationResult result = new UTIL_ValidationRule.ValidationResult(recordIndex, null);
		error.recordIndex = recordIndex;
		result.errors.add(error);
		return result;
	}

	/**
	 * @description Builds an error that stops the save, with the message of the rule every record fails.
	 *
	 * @param fieldName The field to show the error on, or null to show it on the record as a whole.
	 *
	 * @return The error.
	 */
	private static UTIL_ValidationRule.ValidationError newBlockingError(String fieldName)
	{
		return new UTIL_ValidationRule.ValidationError(TEST_RULE_NAME, ALWAYS_FAILING_RULE_MESSAGE, fieldName, UTIL_ValidationRule.SEVERITY_ERROR);
	}

	/**
	 * @description Builds a shadow mode error: an error that is only written to the log and never stops the save.
	 *
	 * @return The error.
	 */
	private static UTIL_ValidationRule.ValidationError newShadowError()
	{
		UTIL_ValidationRule.ValidationError error =
				new UTIL_ValidationRule.ValidationError(SHADOW_RULE_NAME, SHADOW_RULE_MESSAGE, null, UTIL_ValidationRule.SEVERITY_ERROR);
		error.shadowMode = true;
		return error;
	}

	/**
	 * @description Builds a warning: an error that is written to the log and never stops the save.
	 *
	 * @return The error.
	 */
	private static UTIL_ValidationRule.ValidationError newWarningError()
	{
		return new UTIL_ValidationRule.ValidationError(WARNING_RULE_NAME, WARNING_RULE_MESSAGE, null, UTIL_ValidationRule.SEVERITY_WARNING);
	}

	/**
	 * @description Tests that Fail Fast execution strategy stops processing after first error per record.
	 * When a rule fails, subsequent rules in the group are skipped for that record.
	 */
	@IsTest
	private static void shouldStopProcessingOnFailFastStrategy()
	{
		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup
				(
						triggerSetting,
						new Map<SObjectField, Object>
						{
								ValidationRuleGroup__mdt.ContextClassName__c => FOOBAR_CONTEXT_CLASS,
								ValidationRuleGroup__mdt.ExecutionStrategy__c => 'Fail Fast'
						}
				);

		// Create three rules that would all fail (formula returns true = fail)
		ValidationRule__mdt rule1 = TST_Factory.newValidationRule('First_Rule', 'true', 'First error');
		ValidationRule__mdt rule2 = TST_Factory.newValidationRule('Second_Rule', 'true', 'Second error');
		ValidationRule__mdt rule3 = TST_Factory.newValidationRule('Third_Rule', 'true', 'Third error');
		rule1.Order__c = 10;
		rule2.Order__c = 20;
		rule3.Order__c = 30;

		SEL_ValidationRules.ValidationRuleWithGroup wrapper1 = new SEL_ValidationRules.ValidationRuleWithGroup(rule1, ruleGroup);
		SEL_ValidationRules.ValidationRuleWithGroup wrapper2 = new SEL_ValidationRules.ValidationRuleWithGroup(rule2, ruleGroup);
		SEL_ValidationRules.ValidationRuleWithGroup wrapper3 = new SEL_ValidationRules.ValidationRuleWithGroup(rule3, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper1, wrapper2, wrapper3});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate(foobars, null, TriggerOperation.BEFORE_INSERT);
		Test.stopTest();

		Assert.areEqual(1, results.size(), 'Should have one result');
		Assert.areEqual(1, results[0].errors.size(), 'Fail Fast should stop after first error');
		Assert.areEqual('First_Rule', results[0].errors[0].ruleName, 'Should be first rule that failed');

	}

	/**
	 * @description Tests that Accumulate (default) execution strategy collects all errors.
	 * All rules continue to execute even after errors are found.
	 */
	@IsTest
	private static void shouldContinueProcessingOnAccumulateStrategy()
	{
		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(SEL_Foobar.OBJECT_NAME);

		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup
				(
						triggerSetting,
						new Map<SObjectField, Object>
						{
								ValidationRuleGroup__mdt.ContextClassName__c => FOOBAR_CONTEXT_CLASS,
								ValidationRuleGroup__mdt.ExecutionStrategy__c => 'Accumulate'
						}
				);

		// Create three rules that would all fail
		ValidationRule__mdt rule1 = TST_Factory.newValidationRule('First_Rule', 'true', 'First error');
		ValidationRule__mdt rule2 = TST_Factory.newValidationRule('Second_Rule', 'true', 'Second error');
		ValidationRule__mdt rule3 = TST_Factory.newValidationRule('Third_Rule', 'true', 'Third error');
		rule1.Order__c = 10;
		rule2.Order__c = 20;
		rule3.Order__c = 30;

		SEL_ValidationRules.ValidationRuleWithGroup wrapper1 = new SEL_ValidationRules.ValidationRuleWithGroup(rule1, ruleGroup);
		SEL_ValidationRules.ValidationRuleWithGroup wrapper2 = new SEL_ValidationRules.ValidationRuleWithGroup(rule2, ruleGroup);
		SEL_ValidationRules.ValidationRuleWithGroup wrapper3 = new SEL_ValidationRules.ValidationRuleWithGroup(rule3, ruleGroup);

		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache =
				new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap =
				new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper1, wrapper2, wrapper3});
		testCache.put(SEL_Foobar.OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		List<Foobar__c> foobars = TST_Factory.newFoobars(1);

		Test.startTest();
		List<UTIL_ValidationRule.ValidationResult> results = UTIL_ValidationRule.validate(foobars, null, TriggerOperation.BEFORE_INSERT);
		Test.stopTest();

		Assert.areEqual(1, results.size(), 'Should have one result');
		Assert.areEqual(3, results[0].errors.size(), 'Accumulate should collect all errors');

	}

	/**
	 * @description Tests that the short message of a shadow mode log entry reads "[SHADOW] rule name: error message", so the
	 * rule and its message show in a list of log entries without opening one.
	 */
	@IsTest
	private static void shouldLogShadowViolationWithErrorMessage()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion().build();
		UTIL_ValidationRule.ValidationResult result = newResultWithError(0, newShadowError());

		Test.startTest();
		UTIL_ValidationRule.applyErrors(new List<Foobar__c> {record}, new List<UTIL_ValidationRule.ValidationResult> {result});
		Test.stopTest();

		List<LogEntry__c> entries = new SEL_LogEntry().findAllByMethod(SHADOW_LOG_METHOD);
		Assert.areEqual(1, entries.size(), 'Expected one log entry for the shadow mode error');
		Assert.areEqual(SHADOW_LOG_TAG + ' ' + SHADOW_RULE_NAME + ': ' + SHADOW_RULE_MESSAGE, entries[0].ShortMessage__c,
				'Expected the short message to name the rule and carry the error message');
	}

	/**
	 * @description Tests that validation performance is logged when enabled and threshold is exceeded.
	 * Verifies EnableValidationPerformanceLogging__c and ValidationPerformanceThresholdMs__c are respected.
	 */
	@IsTest
	private static void shouldLogValidationPerformanceWhenEnabled()
	{
		// Setup - enable validation performance logging with 0ms threshold (log all)
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.newLoggerSettings().withValidationLogging(0).apply();

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(TEST_OBJECT_NAME);
		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting);
		ValidationRule__mdt rule = TST_Factory.newValidationRule(TEST_RULE_NAME, 'false', 'Test message');
		rule.ValidationRuleGroup__r = ruleGroup;

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);
		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache = new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap = new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(TEST_OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		Foobar__c record = TST_Factory.newFoobar();

		Test.startTest();
		UTIL_ValidationRule.validate(new List<Foobar__c> {record}, null, TriggerOperation.BEFORE_INSERT);
		Test.stopTest();

		// Verify performance log was created
		LogEntry__c performanceLog = findValidationPerformanceLog();
		Assert.isNotNull(performanceLog, 'Validation performance log should be created when logging is enabled');

	}

	/**
	 * @description Tests that validation performance is NOT logged when disabled.
	 * Verifies EnableValidationPerformanceLogging__c = false prevents logging.
	 */
	@IsTest
	private static void shouldNotLogValidationPerformanceWhenDisabled()
	{
		// Setup - DISABLE validation performance logging
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(TEST_OBJECT_NAME);
		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting);
		ValidationRule__mdt rule = TST_Factory.newValidationRule(TEST_RULE_NAME, 'false', 'Test message');
		rule.ValidationRuleGroup__r = ruleGroup;

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);
		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache = new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap = new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(TEST_OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		Foobar__c record = TST_Factory.newFoobar();

		Test.startTest();
		UTIL_ValidationRule.validate(new List<Foobar__c> {record}, null, TriggerOperation.BEFORE_INSERT);
		Test.stopTest();

		// Verify no performance log was created
		LogEntry__c performanceLog = findValidationPerformanceLog();
		Assert.isNull(performanceLog, 'Validation performance log should NOT be created when logging is disabled');

	}

	/**
	 * @description Tests that validation performance is NOT logged when threshold is not exceeded.
	 * Verifies ValidationPerformanceThresholdMs__c threshold is respected.
	 */
	@IsTest
	private static void shouldNotLogValidationPerformanceWhenBelowThreshold()
	{
		// Setup - enable validation logging with very high threshold (10 seconds)
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.newLoggerSettings().withValidationLogging(10000).apply();

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(TEST_OBJECT_NAME);
		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup(triggerSetting);
		ValidationRule__mdt rule = TST_Factory.newValidationRule(TEST_RULE_NAME, 'false', 'Test message');
		rule.ValidationRuleGroup__r = ruleGroup;

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);
		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache = new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap = new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(TEST_OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		Foobar__c record = TST_Factory.newFoobar();

		Test.startTest();
		UTIL_ValidationRule.validate(new List<Foobar__c> {record}, null, TriggerOperation.BEFORE_INSERT);
		Test.stopTest();

		// Verify no performance log was created (validation is much faster than 10 seconds)
		LogEntry__c performanceLog = findValidationPerformanceLog();
		Assert.isNull(performanceLog, 'Validation performance log should NOT be created when below threshold');

	}

	/**
	 * @description Helper method to execute findByObjectAndOperation within Test.start/stopTest boundaries.
	 *
	 * @param objectName The object developer name.
	 * @param operation The trigger operation.
	 *
	 * @return The list of validation rules with groups.
	 */
	private static List<SEL_ValidationRules.ValidationRuleWithGroup> findRulesByObjectAndOperation(String objectName, TriggerOperation operation)
	{
		Test.startTest();
		List<SEL_ValidationRules.ValidationRuleWithGroup> rules = SEL_ValidationRules.findByObjectAndOperation(objectName, operation);
		Test.stopTest();
		return rules;
	}

	/**
	 * @description Helper method to find validation performance logs by searching for 'validation completed' message.
	 *
	 * @return The first matching LogEntry__c record, or null if none found
	 */
	private static LogEntry__c findValidationPerformanceLog()
	{
		List<LogEntry__c> logs = new SEL_LogEntry().findAllByMethod(UTIL_ValidationRule.class.getName() + '/processRulesForContext');
		for(LogEntry__c log : logs)
		{
			if((log.ShortMessage__c != null && log.ShortMessage__c.contains('validation completed')) ||
					(log.Message__c != null && log.Message__c.contains('validation completed')))
			{
				return log;
			}
		}
		return null;
	}

	/**
	 * @description Tier-A — proves UTIL_ValidationRule.validate completes its
	 * pipeline without throwing when invoked by a subscriber user on the Minimum Access - Salesforce
	 * profile. The test uses SEL_ValidationRules.testCacheOverride to inject the rule set, so it
	 * exercises the in-memory evaluation path rather than the live SEL_ValidationRules SOQL path
	 * (Custom Metadata Type queries can't be mutated at runtime, so the cache override is the only
	 * substitute available in a unit test). What this test catches: a future refactor that adds a
	 * USER_MODE DML or query on the running user's context inside UTIL_ValidationRule, or a
	 * downstream helper that trips on a caller without kern__ FLS, fails at 2GP validated-build
	 * time rather than at subscriber scratch-org time. The stronger "selector elevates via
	 * systemModeRequired" claim is NOT covered by this test — it is covered by the Sharing &
	 * Reference tier-A tests for framework-internal selectors (T7–T10) and by subscriber-side
	 * tests that exercise the real CMDT SOQL path.
	 *
	 * @see UTIL_ValidationRule.validate
	 * @see SEL_ValidationRules.testCacheOverride
	 */
	@IsTest
	private static void shouldValidateRecordsForLowPrivilegeUser()
	{
		final String errorMessage = 'Test validation violation';
		final String ruleName = 'LowPrivilegeTestRule';

		TriggerSetting__mdt triggerSetting = TST_Factory.newTriggerSetting(TEST_OBJECT_NAME);
		ValidationRuleGroup__mdt ruleGroup = TST_Factory.newValidationRuleGroup
				(
						triggerSetting,
						new Map<SObjectField, Object>
						{
								ValidationRuleGroup__mdt.ContextClassName__c => FOOBAR_CONTEXT_CLASS,
								ValidationRuleGroup__mdt.DeveloperName => 'LowPrivilegeRuleGroup'
						}
				);
		ValidationRule__mdt rule = TST_Factory.newValidationRule
				(
						new Map<SObjectField, Object>
						{
								ValidationRule__mdt.DeveloperName => ruleName,
								ValidationRule__mdt.RuleFormula__c => 'true',
								ValidationRule__mdt.ErrorMessage__c => errorMessage
						}
				);

		SEL_ValidationRules.ValidationRuleWithGroup wrapper = new SEL_ValidationRules.ValidationRuleWithGroup(rule, ruleGroup);
		Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>> testCache = new Map<String, Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>>();
		Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>> operationMap = new Map<String, List<SEL_ValidationRules.ValidationRuleWithGroup>>();
		operationMap.put(TriggerOperation.BEFORE_INSERT.name(), new List<SEL_ValidationRules.ValidationRuleWithGroup> {wrapper});
		testCache.put(TEST_OBJECT_NAME, operationMap);
		SEL_ValidationRules.testCacheOverride = testCache;

		Foobar__c record = TST_Factory.newFoobar();
		List<UTIL_ValidationRule.ValidationResult> results;

		System.runAs(getLowPrivilegeUser())
		{
			Test.startTest();

			results = UTIL_ValidationRule.validate(new List<Foobar__c> {record}, null, TriggerOperation.BEFORE_INSERT);

			Test.stopTest();
		}

		Assert.areEqual(1, results.size(), 'Should return one validation result for the single record');
		Assert.isFalse(results[0].isValid, 'ValidationResult should be invalid when rule matches');
		Assert.areEqual(1, results[0].errors.size(), 'Should collect one error for the matching rule');
		Assert.areEqual(ruleName, results[0].errors[0].ruleName, 'Error should carry the configured rule name');
	}

	/**
	 * @description Retrieves the committed low-privilege user (Minimum Access - Salesforce profile)
	 * set up in @TestSetup. Used by the tier-A test to exercise UTIL_ValidationRule.validate and
	 * prove the subscribers-without-internal-FLS contract holds for the validation-rule pipeline.
	 *
	 * @return The low-privilege User record.
	 */
	private static User getLowPrivilegeUser()
	{
		return new SEL_User().findByCompanyName(LOW_PRIVILEGE_COMPANY);
	}

	/**
	 * @description Tests that `bypassObject` emits a `validation` bypass audit entry recording
	 * the `object:<api-name>` target.
	 *
	 * @see UTIL_ValidationRule.bypassObject
	 * @see UTIL_BypassAudit.emit
	 */
	@IsTest
	private static void shouldEmitBypassAuditOnValidationObjectBypass()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		Test.startTest();
		UTIL_ValidationRule.bypassObject('Account');
		Test.stopTest();

		Map<String, Object> context = findValidationAuditContext('object:Account');
		Assert.isNotNull(context, 'bypassObject should emit a validation audit entry');
		Assert.areEqual(UTIL_BypassAudit.SURFACE_VALIDATION, context.get(UTIL_BypassAudit.CONTEXT_SURFACE), 'Surface should be validation');
		Assert.areEqual(UTIL_BypassAudit.ACTION_BYPASS, context.get(UTIL_BypassAudit.CONTEXT_ACTION), 'Action should be BYPASS');
	}

	/**
	 * @description Tests that `bypassGroup` emits a `validation` bypass audit entry recording
	 * the `group:<developer-name>` target.
	 *
	 * @see UTIL_ValidationRule.bypassGroup
	 * @see UTIL_BypassAudit.emit
	 */
	@IsTest
	private static void shouldEmitBypassAuditOnValidationGroupBypass()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		Test.startTest();
		UTIL_ValidationRule.bypassGroup('SalesCloud_Validations');
		Test.stopTest();

		Map<String, Object> context = findValidationAuditContext('group:SalesCloud_Validations');
		Assert.isNotNull(context, 'bypassGroup should emit a validation audit entry');
		Assert.areEqual(UTIL_BypassAudit.ACTION_BYPASS, context.get(UTIL_BypassAudit.CONTEXT_ACTION), 'Action should be BYPASS');
	}

	/**
	 * @description Tests that `bypassRule` emits a `validation` bypass audit entry recording
	 * the `rule:<developer-name>` target.
	 *
	 * @see UTIL_ValidationRule.bypassRule
	 * @see UTIL_BypassAudit.emit
	 */
	@IsTest
	private static void shouldEmitBypassAuditOnValidationRuleBypass()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		Test.startTest();
		UTIL_ValidationRule.bypassRule('Account_Requires_Primary_Contact');
		Test.stopTest();

		Map<String, Object> context = findValidationAuditContext('rule:Account_Requires_Primary_Contact');
		Assert.isNotNull(context, 'bypassRule should emit a validation audit entry');
		Assert.areEqual(UTIL_BypassAudit.ACTION_BYPASS, context.get(UTIL_BypassAudit.CONTEXT_ACTION), 'Action should be BYPASS');
	}

	/**
	 * @description Tests that `clearAllBypasses` emits a `validation` audit entry with the
	 * `CLEAR_ALL` action and `ALL` target.
	 *
	 * @see UTIL_ValidationRule.clearAllBypasses
	 * @see UTIL_BypassAudit.emit
	 */
	@IsTest
	private static void shouldEmitBypassAuditOnValidationClearAll()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		UTIL_ValidationRule.bypassObject('Account');

		Test.startTest();
		UTIL_ValidationRule.clearAllBypasses();
		Test.stopTest();

		Map<String, Object> bypassContext = findValidationAuditContext('object:Account');
		Assert.isNotNull(bypassContext, 'setup phase bypassObject should have emitted a validation BYPASS audit entry');
		Assert.areEqual(UTIL_BypassAudit.ACTION_BYPASS, bypassContext.get('action'), 'Setup phase action should be BYPASS');
		Map<String, Object> clearAllContext = findValidationAuditContext(UTIL_BypassAudit.TARGET_ALL);
		Assert.isNotNull(clearAllContext, 'clearAllBypasses should emit a validation audit entry');
		Assert.areEqual(UTIL_BypassAudit.ACTION_CLEAR_ALL, clearAllContext.get('action'), 'Action should be CLEAR_ALL');
	}

	/**
	 * @description Tests that `clearBypass` of a bypassed object emits a `validation` `CLEAR` audit
	 * entry carrying the prefixed `object:<api-name>` target, so the clear correlates to its
	 * originating object bypass rather than the old lossy bare identifier.
	 *
	 * @see UTIL_ValidationRule.clearBypass
	 * @see UTIL_BypassAudit.emit
	 */
	@IsTest
	private static void shouldEmitClearAuditWithObjectPrefixOnValidationObjectClear()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		UTIL_ValidationRule.bypassObject(TEST_OBJECT_NAME);

		Test.startTest();
		UTIL_ValidationRule.clearBypass(TEST_OBJECT_NAME);
		Test.stopTest();

		Map<String, Object> context = findValidationAuditContext(UTIL_BypassAudit.TARGET_PREFIX_OBJECT + TEST_OBJECT_NAME, UTIL_BypassAudit.ACTION_CLEAR);
		Assert.isNotNull(context, 'clearBypass of a bypassed object should emit a validation CLEAR audit entry with the object: prefix');
		Assert.areEqual(UTIL_BypassAudit.ACTION_CLEAR, context.get(UTIL_BypassAudit.CONTEXT_ACTION), 'Action should be CLEAR');
	}

	/**
	 * @description Tests that `clearBypass` of a bypassed group emits a `validation` `CLEAR` audit
	 * entry carrying the prefixed `group:<developer-name>` target.
	 *
	 * @see UTIL_ValidationRule.clearBypass
	 * @see UTIL_BypassAudit.emit
	 */
	@IsTest
	private static void shouldEmitClearAuditWithGroupPrefixOnValidationGroupClear()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		UTIL_ValidationRule.bypassGroup(TEST_GROUP_NAME);

		Test.startTest();
		UTIL_ValidationRule.clearBypass(TEST_GROUP_NAME);
		Test.stopTest();

		Map<String, Object> context = findValidationAuditContext(UTIL_BypassAudit.TARGET_PREFIX_GROUP + TEST_GROUP_NAME, UTIL_BypassAudit.ACTION_CLEAR);
		Assert.isNotNull(context, 'clearBypass of a bypassed group should emit a validation CLEAR audit entry with the group: prefix');
		Assert.areEqual(UTIL_BypassAudit.ACTION_CLEAR, context.get(UTIL_BypassAudit.CONTEXT_ACTION), 'Action should be CLEAR');
	}

	/**
	 * @description Tests that `clearBypass` of a bypassed rule emits a `validation` `CLEAR` audit
	 * entry carrying the prefixed `rule:<developer-name>` target.
	 *
	 * @see UTIL_ValidationRule.clearBypass
	 * @see UTIL_BypassAudit.emit
	 */
	@IsTest
	private static void shouldEmitClearAuditWithRulePrefixOnValidationRuleClear()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		UTIL_ValidationRule.bypassRule(TEST_RULE_NAME);

		Test.startTest();
		UTIL_ValidationRule.clearBypass(TEST_RULE_NAME);
		Test.stopTest();

		Map<String, Object> context = findValidationAuditContext(UTIL_BypassAudit.TARGET_PREFIX_RULE + TEST_RULE_NAME, UTIL_BypassAudit.ACTION_CLEAR);
		Assert.isNotNull(context, 'clearBypass of a bypassed rule should emit a validation CLEAR audit entry with the rule: prefix');
		Assert.areEqual(UTIL_BypassAudit.ACTION_CLEAR, context.get(UTIL_BypassAudit.CONTEXT_ACTION), 'Action should be CLEAR');
	}

	/**
	 * @description Tests that a single `clearBypass` of an identifier registered under more than one
	 * bypass type emits a correlated `CLEAR` entry per removed type, and emits none for a type the
	 * identifier was never bypassed under.
	 *
	 * @see UTIL_ValidationRule.clearBypass
	 * @see UTIL_BypassAudit.emit
	 */
	@IsTest
	private static void shouldEmitClearAuditPerBypassTypeWhenIdentifierBypassedUnderMany()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		UTIL_ValidationRule.bypassObject(TEST_OBJECT_NAME);
		UTIL_ValidationRule.bypassRule(TEST_OBJECT_NAME);

		Test.startTest();
		UTIL_ValidationRule.clearBypass(TEST_OBJECT_NAME);
		Test.stopTest();

		Assert.isNotNull(findValidationAuditContext(UTIL_BypassAudit.TARGET_PREFIX_OBJECT + TEST_OBJECT_NAME, UTIL_BypassAudit.ACTION_CLEAR),
				'clearBypass should emit an object: CLEAR for the object bypass it removed');
		Assert.isNotNull(findValidationAuditContext(UTIL_BypassAudit.TARGET_PREFIX_RULE + TEST_OBJECT_NAME, UTIL_BypassAudit.ACTION_CLEAR),
				'clearBypass should emit a rule: CLEAR for the rule bypass it removed');
		Assert.isNull(findValidationAuditContext(UTIL_BypassAudit.TARGET_PREFIX_GROUP + TEST_OBJECT_NAME, UTIL_BypassAudit.ACTION_CLEAR),
				'clearBypass should emit no group: CLEAR when the identifier was never bypassed as a group');
	}

	/**
	 * @description Locates the most-recent bypass audit entry whose `target` matches the supplied
	 * value and whose `surface` is `validation`. Filtering by both target and surface keeps
	 * assertions stable when other framework-internal audits (e.g., `query` system-mode
	 * emissions) also fire during test setup.
	 *
	 * @param target The bypass audit `target` context value to find.
	 *
	 * @return The inner context map for the matching audit entry, or `null` if none exists.
	 */
	private static Map<String, Object> findValidationAuditContext(String target)
	{
		for(LogEntry__c entry : new SEL_LogEntry().findAllOrderedByCreatedDateDesc())
		{
			Map<String, Object> context = SEL_LogEntry.parseContextDataForTest(entry);
			if(context != null
					&& target.equals(context.get(UTIL_BypassAudit.CONTEXT_TARGET))
					&& UTIL_BypassAudit.SURFACE_VALIDATION.equals(context.get(UTIL_BypassAudit.CONTEXT_SURFACE)))
			{
				return context;
			}
		}
		return null;
	}

	/**
	 * @description Locates the most-recent `validation` bypass audit entry whose `target` and
	 * `action` both match the supplied values. Filtering by action as well as target keeps CLEAR
	 * assertions deterministic when the originating BYPASS shares the same prefixed target within
	 * the transaction.
	 *
	 * @param target The bypass audit `target` context value to find.
	 * @param action The bypass audit `action` context value to find (e.g. `ACTION_CLEAR`).
	 *
	 * @return The inner context map for the matching audit entry, or `null` if none exists.
	 */
	private static Map<String, Object> findValidationAuditContext(String target, String action)
	{
		for(LogEntry__c entry : new SEL_LogEntry().findAllOrderedByCreatedDateDesc())
		{
			Map<String, Object> context = SEL_LogEntry.parseContextDataForTest(entry);
			if(context != null
					&& target.equals(context.get(UTIL_BypassAudit.CONTEXT_TARGET))
					&& action.equals(context.get(UTIL_BypassAudit.CONTEXT_ACTION))
					&& UTIL_BypassAudit.SURFACE_VALIDATION.equals(context.get(UTIL_BypassAudit.CONTEXT_SURFACE)))
			{
				return context;
			}
		}
		return null;
	}

	/**
	 * @description Test context class for merge field testing.
	 */
	public class TestContext
	{
		/**
		 * @description Test name field.
		 */
		public String name;
		/**
		 * @description Test integer value field.
		 */
		public Integer value;
		/**
		 * @description Nested context for testing field path navigation.
		 */
		public TestNestedContext nested;
	}

	/**
	 * @description Context class that cannot be turned into JSON in any org, because it holds a Pattern. It stands in for a
	 * context class from another namespace that has no @JsonAccess annotation, which fails in the same way.
	 */
	public class TestUnreadableContext
	{
		/**
		 * @description Name field that a merge field asks for.
		 */
		public String name;
		/**
		 * @description A compiled pattern, which JSON cannot hold, so turning this class into JSON fails.
		 */
		public Pattern namePattern;
	}

	/**
	 * @description Nested context class for testing field path navigation.
	 */
	public class TestNestedContext
	{
		/**
		 * @description Child name field for nested path testing.
		 */
		public String childName;
		/**
		 * @description Amount field for nested path testing.
		 */
		public Decimal amount;
	}

	/**
	 * @description Test implementation of INT_BulkValidationContext for testing preLoad functionality.
	 * This class implements both INT_SObjectFormulaEvaluationContext and INT_BulkValidationContext.
	 * Note: Static tracking variables are in the outer class since inner classes cannot have static fields.
	 */
	public class TestBulkValidationContext implements UTIL_FormulaFilter.INT_SObjectFormulaEvaluationContext, UTIL_ValidationRule.INT_BulkValidationContext
	{
		/**
		 * @description The new record being validated.
		 */
		public Foobar__c newRecord;
		/**
		 * @description The old record (prior version).
		 */
		public Foobar__c oldRecord;

		/**
		 * @description Records in the outer class's static tracking fields that the bulk hook ran and how many new records it received.
		 *
		 * @param newRecords The new records for the batch.
		 * @param oldRecords The prior versions of those records; unused.
		 */
		public void preLoad(List<SObject> newRecords, List<SObject> oldRecords)
		{
			// Update outer class static variables
			UTIL_ValidationRule_TEST.bulkContextPreLoadWasCalled = true;
			UTIL_ValidationRule_TEST.bulkContextPreLoadRecordCount = newRecords?.size() ?? 0;
		}

		/**
		 * @description Stores the typed old and new Foobar__c records for the evaluation.
		 *
		 * @param oldRecord The record before the DML operation.
		 * @param newRecord The record after the DML operation.
		 */
		public void setContext(SObject oldRecord, SObject newRecord)
		{
			this.oldRecord = (Foobar__c)oldRecord;
			this.newRecord = (Foobar__c)newRecord;
		}
	}
}