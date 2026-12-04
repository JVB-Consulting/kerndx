// SPDX-License-Identifier: Apache-2.0
/**
 * @description Tests for SVC_EncryptedValue, the class that keeps a value a masking rule hid, encrypted, opens it again
 * only for the work it belongs to, makes the keyed fingerprint of a request, and owns the org's encryption key.
 *
 * Many tests of this class save a row of the EncryptionKey__c setting. The org has one key row, and tests that save it
 * at the same time would get in each other's way. So no test of this class runs in parallel with other tests.
 *
 * Other test classes also save the key row for real, whenever a save of theirs keeps a hidden value.
 *
 * @see SVC_EncryptedValue
 *
 * @author Jason van Beukering
 *
 * @group Masking
 *
 * @date November 2026, December 2026
 */
@IsTest(seeAllData=false isParallel=false)
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs,PMD.CognitiveComplexity,PMD.CyclomaticComplexity,PMD.NcssTypeCount')
private class SVC_EncryptedValue_TEST
{
	/**
	 * @description The service name of the API call whose value is kept.
	 */
	private static final String SERVICE_NAME = SVC_EncryptedValue_TEST.class.getName();

	/**
	 * @description The service name of another service, which the encrypted text must not open for.
	 */
	private static final String OTHER_SERVICE_NAME = SEL_ApiSetting.class.getName();

	/**
	 * @description The chain name of the chain run whose value is kept.
	 */
	private static final String CHAIN_NAME = SVC_EncryptedValue.class.getName();

	/**
	 * @description The triggering record value of the call whose value is kept: an order number from another system.
	 */
	private static final String TRIGGERING_RECORD_VALUE = 'ORDER-1001';

	/**
	 * @description The triggering record value of another order, which the encrypted text must not open for.
	 */
	private static final String OTHER_TRIGGERING_RECORD_VALUE = 'ORDER-1002';

	/**
	 * @description A real text that is hard to carry through JSON and encryption unchanged: quotes, backslashes, line
	 * ends, a tab and characters outside ASCII, including one that needs two UTF-16 code units.
	 */
	private static final String HARD_REAL_TEXT = 'Card "4111 1111" path C:\\data\\file\r\nnext line\ttab é 日本 '
			+ String.fromCharArray(new List<Integer> {128512});

	/**
	 * @description A real text that is a JSON number with a trailing zero, which a number reader would change.
	 */
	private static final String JSON_NUMBER_REAL_TEXT = '12.50';

	/**
	 * @description The masked text that stands in the working field in place of its real text.
	 */
	private static final String MASKED_TEXT = 'Card "****" path ****';

	/**
	 * @description Another masked text, as if the working field had been changed after the value was kept.
	 */
	private static final String OTHER_MASKED_TEXT = '****';

	/**
	 * @description The number of hexadecimal characters in a SHA-256 hash.
	 */
	private static final Integer SHA256_HEXADECIMAL_LENGTH = 64;

	/**
	 * @description The number of days a kept value can be used, the same for every call, issue and run.
	 */
	private static final Integer DAYS_A_VALUE_CAN_BE_USED = 14;

	/**
	 * @description How many minutes past, or short of, the end of its period a value was kept.
	 */
	private static final Integer ONE_MINUTE = 1;

	/**
	 * @description The character every generated real text is made of.
	 */
	private static final String FILL_CHARACTER = 'a';

	/**
	 * @description The character that separates the three parts of the encrypted text: the initial value, the
	 * encrypted data and the check.
	 */
	private static final String PART_SEPARATOR = ':';

	/**
	 * @description The number of parts in the encrypted text.
	 */
	private static final Integer PART_COUNT = 3;

	/**
	 * @description The two Base64 characters used to change one character of a part: the first is used unless the
	 * part already starts with it.
	 */
	private static final List<String> REPLACEMENT_CHARACTERS = new List<String> {'A', 'B'};

	/**
	 * @description Text that is not an encrypted kept value at all.
	 */
	private static final String NOT_ENCRYPTED_TEXT = 'not an encrypted value';

	/**
	 * @description A text put where the kept text holds a moment, so the part is of the wrong kind.
	 */
	private static final String WRONG_KIND_TEXT = 'not a moment';

	/**
	 * @description The type name of the error that a part of the wrong kind raises when the kept text is read.
	 */
	private static final String JSON_ERROR_TYPE_NAME = 'System.JSONException';

	/**
	 * @description The real text lengths the measurement test runs for, before the largest text that fits.
	 */
	private static final List<Integer> MEASURED_REAL_TEXT_LENGTHS = new List<Integer> {1000, 10000, 32768};

	/**
	 * @description A real text that no description, hash or type name could hold by chance, used to prove that the
	 * text of a result never shows a real text.
	 */
	private static final String DISTINCTIVE_REAL_TEXT = 'Only the real text says this';

	/**
	 * @description The text SVC_EncryptedValue puts before a masked text when it makes its hash.
	 */
	private static final String MASKED_TEXT_HASH_PREFIX = 'maskedText:';

	/**
	 * @description How many minutes a first moment may lie ahead of now and still open, as SVC_EncryptedValue allows
	 * for clocks that differ slightly.
	 */
	private static final Integer CLOCK_TOLERANCE_MINUTES = 5;

	/**
	 * @description How many seconds inside the five minutes a first moment lies in the tests that must still open it: a
	 * first moment four and a half minutes ahead of now. It opens with five minutes allowed, and it would not open with
	 * four.
	 */
	private static final Integer SECONDS_INSIDE_CLOCK_TOLERANCE = 30;

	/**
	 * @description The name of the kept text's entry that holds the owner's name, as SVC_EncryptedValue writes it.
	 */
	private static final String RAW_KEY_OWNER = 'owner';

	/**
	 * @description The name of the kept text's entry that holds the triggering record value.
	 */
	private static final String RAW_KEY_TRIGGERING_RECORD = 'triggeringRecord';

	/**
	 * @description The name of the kept text's entry that holds the real text.
	 */
	private static final String RAW_KEY_REAL_TEXT = 'realText';

	/**
	 * @description The name of the kept text's entry that holds the hash of the masked text.
	 */
	private static final String RAW_KEY_MASKED_TEXT_HASH = 'maskedTextHash';

	/**
	 * @description The name of the kept text's entry that holds the first moment.
	 */
	private static final String RAW_KEY_FIRST_MOMENT = 'firstMoment';

	/**
	 * @description The 64 characters of Base64, in the order of the values they stand for.
	 */
	private static final String BASE64_ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

	/**
	 * @description The character Base64 adds at the end to fill the last group.
	 */
	private static final String BASE64_PADDING = '=';

	/**
	 * @description The share of the synchronous CPU limit that one encrypt and one open of any measured size must stay
	 * under: one part in this number.
	 */
	private static final Integer CPU_LIMIT_SHARE = 10;

	/**
	 * @description The share of the synchronous heap limit that one opened kept value of the largest size must stay
	 * under: one part in this number.
	 */
	private static final Integer HEAP_LIMIT_SHARE = 10;

	/**
	 * @description White space that the platform removes from the end of a long text field when it saves it: a space
	 * and a line end.
	 */
	private static final String TRAILING_WHITE_SPACE = ' \r\n';

	/**
	 * @description White space put before a text, to prove it is removed from the start as well: a tab and a space.
	 */
	private static final String LEADING_WHITE_SPACE = '\t ';

	/**
	 * @description The length of a 256-bit key, in bytes.
	 */
	private static final Integer KEY_LENGTH_IN_BYTES = 32;

	/**
	 * @description A text that is valid Base64 but holds only 5 bytes ("short"), so it is not a 256-bit key.
	 */
	private static final String ENCODED_KEY_OF_WRONG_LENGTH = 'c2hvcnQ=';

	/**
	 * @description A text that is not Base64 at all, because it holds characters Base64 never uses.
	 */
	private static final String TEXT_THAT_IS_NOT_BASE64 = '*** not a key ***';

	/**
	 * @description A text with only a space. The platform saves it as an empty field, so the row has no key text.
	 */
	private static final String BLANK_KEY_TEXT = ' ';

	/**
	 * @description The message of the error a failed read raises in a test. A warning must never repeat it, because a
	 * real error message could quote the row's text.
	 */
	private static final String ERROR_MESSAGE_THAT_MUST_NOT_BE_LOGGED = 'Error text that no warning may repeat';

	/**
	 * @description The number of queries two reads of a key make when the first read may keep its answer in memory.
	 */
	private static final Integer QUERIES_FOR_TWO_READS_OF_A_HELD_ANSWER = 1;

	/**
	 * @description A request's parameter text, as a handler writes it.
	 */
	private static final String REQUEST_PARAMETERS = '{"orderNumber":"ORDER-1001","cardNumber":"4111111111111111"}';

	/**
	 * @description Another request's parameter text: the same order with another card.
	 */
	private static final String OTHER_REQUEST_PARAMETERS = '{"orderNumber":"ORDER-1001","cardNumber":"5500000000000004"}';

	/**
	 * @description The parameter text of REQUEST_PARAMETERS after a masking rule hid the card number.
	 */
	private static final String MASKED_REQUEST_PARAMETERS = '{"orderNumber":"ORDER-1001","cardNumber":"[CARD_REDACTED]"}';

	/**
	 * @description The card number in REQUEST_PARAMETERS, which the test card rule hides.
	 */
	private static final String CARD_NUMBER = '4111111111111111';

	/**
	 * @description A request's parameter text with another card that the test card rule hides, as a later save of the
	 * same record brings it.
	 */
	private static final String CHANGED_REQUEST_PARAMETERS = '{"orderNumber":"ORDER-1001","cardNumber":"4111111111111129"}';

	/**
	 * @description MASKED_REQUEST_PARAMETERS with the order number changed by hand, and nothing in it for a rule to hide.
	 */
	private static final String EDITED_MASKED_REQUEST_PARAMETERS = '{"orderNumber":"ORDER-1003","cardNumber":"[CARD_REDACTED]"}';

	/**
	 * @description Parameters whose secret only the test JSON rule hides: the value under the key cardNumber holds no
	 * card number, so the test card rule finds nothing in it.
	 */
	private static final String PARAMETERS_FOR_THE_JSON_RULE = '{"orderNumber":"ORDER-1001","cardNumber":"SECRET-CODE-77"}';

	/**
	 * @description Parameters whose secret only the test card rule hides: the card number sits under a key the JSON rule
	 * does not name.
	 */
	private static final String PARAMETERS_FOR_THE_CARD_RULE = '{"orderNumber":"ORDER-1001","note":"card 4111111111111111"}';

	/**
	 * @description The pattern of the test card rule: a card number that starts with 4111, anywhere in a text.
	 */
	private static final String CARD_PATTERN = '4111\\d{12}';

	/**
	 * @description The pattern of the test JSON rule: the name of the key whose value it hides.
	 */
	private static final String CARD_KEY_PATTERN = 'cardNumber';

	/**
	 * @description The text both test rules write in place of what they hide.
	 */
	private static final String CARD_REPLACEMENT = '[CARD_REDACTED]';

	/**
	 * @description The name of the test card rule.
	 */
	private static final String CARD_RULE_NAME = 'KeptValueCardRule';

	/**
	 * @description The name of the test JSON rule.
	 */
	private static final String JSON_RULE_NAME = 'KeptValueJsonRule';

	/**
	 * @description A chain context with nothing in it for a rule to hide, as a step saves it.
	 */
	private static final String CONTEXT_OF_THE_FIRST_STEP = '{"step":1,"orderNumber":"ORDER-1001"}';

	/**
	 * @description The context a later step saves, with nothing in it for a rule to hide.
	 */
	private static final String CONTEXT_OF_THE_SECOND_STEP = '{"step":2,"orderNumber":"ORDER-1001"}';

	/**
	 * @description A chain context that holds a card number the test card rule hides.
	 */
	private static final String CONTEXT_WITH_A_CARD = '{"step":1,"cardNumber":"4111111111111111"}';

	/**
	 * @description How many days before now the stored kept values of the tests about a later save were first kept.
	 * It is far enough back that a first moment taken again at the save is told apart from it.
	 */
	private static final Integer DAYS_SINCE_THE_FIRST_MOMENT = 3;

	/**
	 * @description The number of characters before the card number in a request whose kept value is too long for the
	 * encrypted field. The parameters fit their own field, but the encrypted text of them does not.
	 */
	private static final Integer LENGTH_OF_A_TEXT_TOO_LONG_TO_KEEP = 100000;

	/**
	 * @description The number of characters after the card number in a parameter longer than the Request Parameters field
	 * of an API call, which holds 131,072.
	 */
	private static final Integer LENGTH_OF_PARAMETERS_LONGER_THAN_THEIR_FIELD = 140000;

	/**
	 * @description The response body the mocked service sends back to the test handler.
	 */
	private static final String EMPTY_RESPONSE_BODY = '{}';

	/**
	 * @description The name of the request parameter the test handler's call carries.
	 */
	private static final String PARAMETER_NAME = 'cardNumber';

	/**
	 * @description The part of the encrypted text that a test changes to make it fail its check: the encrypted data.
	 */
	private static final Integer ENCRYPTED_DATA_PART = 1;

	/**
	 * @description The number of calls saved together in the tests of a large save: the most one trigger run handles.
	 */
	private static final Integer CALLS_IN_ONE_SAVE = 200;

	/**
	 * @description The most queries a save of CALLS_IN_ONE_SAVE calls may make: one part in this number of the calls. A
	 * save that read the key once for each call would make at least one query for each call.
	 */
	private static final Integer QUERY_SHARE_OF_THE_CALLS = 10;

	/**
	 * @description The share of the heap that a kept value may hold beside its encrypted text once it is kept: one
	 * part in this number of the real text's length. The real text is held once, by the caller, so keeping it adds no
	 * second copy.
	 */
	private static final Integer REAL_TEXT_SHARE_ALLOWED_BESIDE_THE_ENCRYPTED_TEXT = 10;

	/**
	 * @description The most callouts one transaction makes, mocked ones included (100), so the most calls the dispatcher
	 * could be handed at once. A queued job now sends fewer (22), so this bound is larger than any job.
	 */
	private static final Integer CALLS_IN_ONE_JOB = FLOW_CallApiAsync.MAXIMUM_CALLOUT_JOB_SIZE;

	/**
	 * @description The number of kept calls the test hands to the dispatcher in one transaction. The dispatcher saves
	 * each call it sends with statements of its own, about two for each call, and a transaction may run at most 150
	 * statements that change data. So 50 calls fit, while a read of the encrypted field call by call would still cost
	 * far more queries than the test allows.
	 */
	private static final Integer CALLS_IN_ONE_DISPATCH = 50;

	/**
	 * @description The queries it takes to load the encrypted field onto a whole list of calls, or to read it by Id for
	 * one record.
	 */
	private static final Integer ONE_QUERY = 1;

	/**
	 * @description The warnings logged when both a call and an issue are refused.
	 */
	private static final Integer TWO_REFUSALS = 2;

	/**
	 * @description The real parameters of a call sent by the dispatcher in these tests, as the handler writes them.
	 */
	private static final String REAL_PARAMETERS_OF_A_SENT_CALL = new DTO_NameValues(new Map<String, String> {PARAMETER_NAME => CARD_NUMBER}).serialize();

	/**
	 * @description The value of the parameter PARAMETER_NAME that the last call given to a KeptValueTestOutbound handler
	 * carried, as the handler read it from the call's parameters.
	 */
	private static String parameterValueRead;

	/**
	 * @description The working field of each object whose real text is kept: the request parameters of an API call and
	 * of an API issue, and the context of a chain run.
	 */
	private static final Map<SObjectType, SObjectField> WORKING_FIELD_BY_OBJECT = new Map<SObjectType, SObjectField>
	{
			ApiCall__c.SObjectType => ApiCall__c.RequestParameters__c,
			ApiIssue__c.SObjectType => ApiIssue__c.RequestParameters__c,
			AsyncChainExecution__c.SObjectType => AsyncChainExecution__c.ContextData__c
	};

	/**
	 * @description The encrypted field of each object, which holds the encrypted text of its working field.
	 */
	private static final Map<SObjectType, SObjectField> ENCRYPTED_FIELD_BY_OBJECT = new Map<SObjectType, SObjectField>
	{
			ApiCall__c.SObjectType => ApiCall__c.HiddenRequestParameters__c,
			ApiIssue__c.SObjectType => ApiIssue__c.HiddenRequestParameters__c,
			AsyncChainExecution__c.SObjectType => AsyncChainExecution__c.HiddenContextData__c
	};

	/**
	 * @description The Reusable Data Protection field of each object: the field that says Encrypted or Masked.
	 */
	private static final Map<SObjectType, SObjectField> PROTECTION_FIELD_BY_OBJECT = new Map<SObjectType, SObjectField>
	{
			ApiCall__c.SObjectType => ApiCall__c.ReusableDataProtection__c,
			ApiIssue__c.SObjectType => ApiIssue__c.ReusableDataProtection__c,
			AsyncChainExecution__c.SObjectType => AsyncChainExecution__c.ReusableDataProtection__c
	};

	/**
	 * @description The fields the tests read back from the stored row of each object.
	 */
	private static final Map<SObjectType, List<SObjectField>> STORED_FIELDS_BY_OBJECT = new Map<SObjectType, List<SObjectField>>
	{
			ApiCall__c.SObjectType => new List<SObjectField>
			{
					ApiCall__c.ServiceName__c, ApiCall__c.TriggeringRecordId__c, ApiCall__c.Direction__c, ApiCall__c.Status__c, ApiCall__c.RequestParameters__c,
					ApiCall__c.HiddenRequestParameters__c, ApiCall__c.ReusableDataProtection__c
			},
			ApiIssue__c.SObjectType => new List<SObjectField>
			{
					ApiIssue__c.ServiceName__c, ApiIssue__c.TriggeringRecordId__c, ApiIssue__c.Direction__c, ApiIssue__c.Status__c, ApiIssue__c.RequestParameters__c,
					ApiIssue__c.HiddenRequestParameters__c, ApiIssue__c.ReusableDataProtection__c, ApiIssue__c.RequestParametersHash__c
			},
			AsyncChainExecution__c.SObjectType => new List<SObjectField>
			{
					AsyncChainExecution__c.ChainName__c, AsyncChainExecution__c.Status__c, AsyncChainExecution__c.ContextData__c,
					AsyncChainExecution__c.InitialContextData__c, AsyncChainExecution__c.HiddenContextData__c, AsyncChainExecution__c.ReusableDataProtection__c
			}
	};

	/**
	 * @description Tests that a value kept for a call opens for a record of the same service and triggering record, and
	 * gives back the real text. The record needs no Id, and an API issue of the same work opens it too, because the
	 * encrypted text is tied to the work, not to the row it sits on.
	 */
	@IsTest
	private static void opensForTheSameServiceAndTriggeringRecord()
	{
		Blob key = SVC_EncryptedValue.readOrCreateKey();
		ApiCall__c call = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, MASKED_TEXT);
		ApiIssue__c issue = (ApiIssue__c)TST_Builder.of(ApiIssue__c.SObjectType).withoutInsertion()
				.withOverride(ApiIssue__c.ServiceName__c, SERVICE_NAME)
				.withOverride(ApiIssue__c.TriggeringRecordId__c, TRIGGERING_RECORD_VALUE)
				.withOverride(ApiIssue__c.RequestParameters__c, MASKED_TEXT)
				.build();
		String encryptedText = SVC_EncryptedValue.encryptKeptValue(new SVC_EncryptedValue.KeptValue(call, HARD_REAL_TEXT, MASKED_TEXT, Datetime.now()), key);

		SVC_EncryptedValue.OpeningResult onTheCall = SVC_EncryptedValue.openKeptValue(encryptedText, call, ApiCall__c.RequestParameters__c, key);
		SVC_EncryptedValue.OpeningResult onTheIssue = SVC_EncryptedValue.openKeptValue(encryptedText, issue, ApiIssue__c.RequestParameters__c, key);

		Assert.isNull(call.Id, 'Expected the call to have no Id, so the test proves no Id is needed');
		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.OPENED, onTheCall.outcome, 'Expected the value to open for its own call');
		assertSameBytes(HARD_REAL_TEXT, onTheCall.keptValue.realText, 'the real text');
		Assert.areEqual(SERVICE_NAME, onTheCall.keptValue.ownerName, 'Expected the owner the value was kept for');
		Assert.areEqual(TRIGGERING_RECORD_VALUE, onTheCall.keptValue.triggeringRecordValue, 'Expected the triggering record the value was kept for');
		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.OPENED, onTheIssue.outcome, 'Expected the value to open for an issue of the same work');
	}

	/**
	 * @description Tests that a value kept for one service does not open for a record of another service, even with
	 * the same triggering record and masked text.
	 */
	@IsTest
	private static void refusesAnotherService()
	{
		Blob key = SVC_EncryptedValue.readOrCreateKey();
		ApiCall__c call = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, MASKED_TEXT);
		ApiCall__c callOfAnotherService = newCall(OTHER_SERVICE_NAME, TRIGGERING_RECORD_VALUE, MASKED_TEXT);

		SVC_EncryptedValue.OpeningResult result = encryptAndOpen(call, callOfAnotherService, Datetime.now(), key);

		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.UNREADABLE, result.outcome, 'Expected a value of another service to be refused');
		Assert.isNull(result.keptValue, 'Expected no kept value for another service');
	}

	/**
	 * @description Tests that a value kept for one triggering record does not open for a record of another triggering
	 * record, even with the same service and masked text.
	 */
	@IsTest
	private static void refusesAnotherTriggeringRecord()
	{
		Blob key = SVC_EncryptedValue.readOrCreateKey();
		ApiCall__c call = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, MASKED_TEXT);
		ApiCall__c callOfAnotherRecord = newCall(SERVICE_NAME, OTHER_TRIGGERING_RECORD_VALUE, MASKED_TEXT);

		SVC_EncryptedValue.OpeningResult result = encryptAndOpen(call, callOfAnotherRecord, Datetime.now(), key);

		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.UNREADABLE, result.outcome, 'Expected a value of another triggering record to be refused');
		Assert.isNull(result.keptValue, 'Expected no kept value for another triggering record');
	}

	/**
	 * @description Tests that a blank triggering record is compared as blank: a value kept with none opens for a record
	 * whose value is empty or only a space, does not open for a record that has one, and a value kept for a record that
	 * has one does not open for a record with none. A chain run has no triggering record, so its value opens for the run.
	 */
	@IsTest
	private static void comparesABlankTriggeringRecordAsBlank()
	{
		Blob key = SVC_EncryptedValue.readOrCreateKey();
		ApiCall__c callWithNone = newCall(SERVICE_NAME, null, MASKED_TEXT);
		ApiCall__c callWithASpace = newCall(SERVICE_NAME, UTIL_String.SPACE, MASKED_TEXT);
		ApiCall__c callWithOne = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, MASKED_TEXT);
		AsyncChainExecution__c run = (AsyncChainExecution__c)TST_Builder.of(AsyncChainExecution__c.SObjectType).withoutInsertion()
				.withOverride(AsyncChainExecution__c.ChainName__c, CHAIN_NAME)
				.withOverride(AsyncChainExecution__c.ContextData__c, MASKED_TEXT)
				.build();
		String encryptedForRun = SVC_EncryptedValue.encryptKeptValue(new SVC_EncryptedValue.KeptValue(run, HARD_REAL_TEXT, MASKED_TEXT, Datetime.now()), key);

		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.OPENED, encryptAndOpen(callWithNone, callWithASpace, Datetime.now(), key).outcome,
				'Expected no triggering record and one of only a space to compare as the same');
		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.UNREADABLE, encryptAndOpen(callWithNone, callWithOne, Datetime.now(), key).outcome,
				'Expected a value kept with no triggering record to be refused for a record that has one');
		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.UNREADABLE, encryptAndOpen(callWithOne, callWithNone, Datetime.now(), key).outcome,
				'Expected a value kept with a triggering record to be refused for a record that has none');
		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.OPENED,
				SVC_EncryptedValue.openKeptValue(encryptedForRun, run, AsyncChainExecution__c.ContextData__c, key).outcome,
				'Expected the value of a chain run, which has no triggering record, to open for the run');
	}

	/**
	 * @description Tests that a value does not open when the text in the working field is no longer the masked text it
	 * was kept with, so the framework never sends a request the record no longer shows. White space at the start and
	 * the end of the field does not count as a change, because the platform removes it when it saves the field.
	 */
	@IsTest
	private static void refusesAChangedMask()
	{
		Blob key = SVC_EncryptedValue.readOrCreateKey();
		ApiCall__c call = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, MASKED_TEXT);
		ApiCall__c callWithAnotherMask = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, OTHER_MASKED_TEXT);
		ApiCall__c callWithWhiteSpace = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, LEADING_WHITE_SPACE + MASKED_TEXT + TRAILING_WHITE_SPACE);

		SVC_EncryptedValue.OpeningResult changed = encryptAndOpen(call, callWithAnotherMask, Datetime.now(), key);
		SVC_EncryptedValue.OpeningResult withWhiteSpace = encryptAndOpen(call, callWithWhiteSpace, Datetime.now(), key);

		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.UNREADABLE, changed.outcome, 'Expected a changed masked text to be refused');
		Assert.isNull(changed.keptValue, 'Expected no kept value for a changed masked text');
		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.OPENED, withWhiteSpace.outcome, 'Expected white space at the start and the end not to count as a change');
	}

	/**
	 * @description Tests that a value can be used for RETENTION_DAYS days from its first moment: a value kept that many
	 * days and one minute ago is refused as expired, and one kept a minute less long ago opens.
	 */
	@IsTest
	private static void refusesAfterThePeriod()
	{
		Blob key = SVC_EncryptedValue.readOrCreateKey();
		ApiCall__c call = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, MASKED_TEXT);
		Datetime periodStart = Datetime.now().addDays(-SVC_EncryptedValue.RETENTION_DAYS);

		SVC_EncryptedValue.OpeningResult pastThePeriod = encryptAndOpen(call, call, periodStart.addMinutes(-ONE_MINUTE), key);
		SVC_EncryptedValue.OpeningResult insideThePeriod = encryptAndOpen(call, call, periodStart.addMinutes(ONE_MINUTE), key);

		Assert.areEqual(DAYS_A_VALUE_CAN_BE_USED, SVC_EncryptedValue.RETENTION_DAYS, 'Expected a value to be usable for 14 days');
		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.EXPIRED, pastThePeriod.outcome, 'Expected a value past its period to be expired');
		Assert.isNull(pastThePeriod.keptValue, 'Expected no kept value from an expired text');
		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.OPENED, insideThePeriod.outcome, 'Expected a value inside its period to open');
	}

	/**
	 * @description Tests that a change of one character in any of the three parts of the encrypted text (the initial
	 * value, the encrypted data, the check) makes the value unreadable. The check alone catches a change in the last
	 * part, so this also proves the class never opens a text whose check fails.
	 */
	@IsTest
	private static void refusesOneChangedCharacter()
	{
		Blob key = SVC_EncryptedValue.readOrCreateKey();
		ApiCall__c call = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, MASKED_TEXT);
		String encryptedText = SVC_EncryptedValue.encryptKeptValue(new SVC_EncryptedValue.KeptValue(call, HARD_REAL_TEXT, MASKED_TEXT, Datetime.now()), key);

		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.OPENED,
				SVC_EncryptedValue.openKeptValue(encryptedText, call, ApiCall__c.RequestParameters__c, key).outcome, 'Expected the text as written to open');
		for(Integer partIndex = 0; partIndex < PART_COUNT; partIndex++)
		{
			SVC_EncryptedValue.OpeningResult result =
					SVC_EncryptedValue.openKeptValue(changeOneCharacter(encryptedText, partIndex), call, ApiCall__c.RequestParameters__c, key);

			Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.UNREADABLE, result.outcome, 'Expected a change in part ' + partIndex + ' to be refused');
			Assert.isNull(result.keptValue, 'Expected no kept value from a changed text, part ' + partIndex);
		}
	}

	/**
	 * @description Tests that a value does not open without a key, or with another key.
	 */
	@IsTest
	private static void refusesWithoutTheKey()
	{
		Blob key = SVC_EncryptedValue.readOrCreateKey();
		ApiCall__c call = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, MASKED_TEXT);
		String encryptedText = SVC_EncryptedValue.encryptKeptValue(new SVC_EncryptedValue.KeptValue(call, HARD_REAL_TEXT, MASKED_TEXT, Datetime.now()), key);

		SVC_EncryptedValue.OpeningResult noKey = SVC_EncryptedValue.openKeptValue(encryptedText, call, ApiCall__c.RequestParameters__c, null);
		SVC_EncryptedValue.OpeningResult otherKey =
				SVC_EncryptedValue.openKeptValue(encryptedText, call, ApiCall__c.RequestParameters__c, UTIL_Crypto.generateEncryptionKey());

		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.UNREADABLE, noKey.outcome, 'Expected no key to be refused');
		Assert.isNull(noKey.keptValue, 'Expected no kept value without a key');
		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.UNREADABLE, otherKey.outcome, 'Expected another key to be refused');
		Assert.isNull(otherKey.keptValue, 'Expected no kept value with another key');
	}

	/**
	 * @description Tests that a real text comes back byte for byte: a JSON number with a trailing zero, which a number
	 * reader would change, and a text with quotes, backslashes, line ends and characters outside ASCII. The first moment
	 * comes back to the millisecond.
	 */
	@IsTest
	private static void keepsAJsonNumberAndTextWhole()
	{
		Blob key = SVC_EncryptedValue.readOrCreateKey();
		ApiCall__c call = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, MASKED_TEXT);
		Datetime firstMoment = Datetime.now();

		SVC_EncryptedValue.OpeningResult jsonNumber = SVC_EncryptedValue.openKeptValue(SVC_EncryptedValue.encryptKeptValue(
				new SVC_EncryptedValue.KeptValue(call, JSON_NUMBER_REAL_TEXT, MASKED_TEXT, firstMoment), key), call, ApiCall__c.RequestParameters__c, key);
		SVC_EncryptedValue.OpeningResult text = SVC_EncryptedValue.openKeptValue(SVC_EncryptedValue.encryptKeptValue(
				new SVC_EncryptedValue.KeptValue(call, HARD_REAL_TEXT, MASKED_TEXT, firstMoment), key), call, ApiCall__c.RequestParameters__c, key);

		assertSameBytes(JSON_NUMBER_REAL_TEXT, jsonNumber.keptValue?.realText, 'the JSON number');
		assertSameBytes(HARD_REAL_TEXT, text.keptValue?.realText, 'the hard real text');
		Assert.areEqual(firstMoment, text.keptValue.firstMoment, 'Expected the first moment to the millisecond');
		Assert.areEqual(SVC_EncryptedValue.buildMaskedTextHash(MASKED_TEXT), text.keptValue.maskedTextHash, 'Expected the hash of the masked text');
	}

	/**
	 * @description Tests that a record whose owner name is blank never opens a value, even when the value names the
	 * same blank owner.
	 */
	@IsTest
	private static void shouldRefuseARecordWithABlankOwner()
	{
		Blob key = UTIL_Crypto.generateEncryptionKey();
		ApiCall__c call = newCall(UTIL_String.SPACE, TRIGGERING_RECORD_VALUE, MASKED_TEXT);

		SVC_EncryptedValue.OpeningResult result = encryptAndOpen(call, call, Datetime.now(), key);

		Assert.areEqual(UTIL_String.SPACE, call.ServiceName__c, 'Expected the call to hold a service name of only a space');
		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.UNREADABLE, result.outcome, 'Expected a record with a blank owner to be refused');
		Assert.isNull(result.keptValue, 'Expected no kept value for a record with a blank owner');
	}

	/**
	 * @description Tests that a first moment more than five minutes later than now is refused as unreadable: no value
	 * is kept in the future, and two servers' clocks differ by far less, so such a text was not written by
	 * SVC_EncryptedValue.
	 */
	@IsTest
	private static void shouldRefuseAFirstMomentTooFarAheadOfNow()
	{
		Blob key = UTIL_Crypto.generateEncryptionKey();
		ApiCall__c call = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, MASKED_TEXT);

		SVC_EncryptedValue.OpeningResult result = encryptAndOpen(call, call, Datetime.now().addMinutes(CLOCK_TOLERANCE_MINUTES + ONE_MINUTE), key);

		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.UNREADABLE, result.outcome, 'Expected a first moment more than five minutes ahead to be refused');
		Assert.isNull(result.keptValue, 'Expected no kept value for a first moment more than five minutes ahead');
	}

	/**
	 * @description Tests that a first moment a little ahead of now, within five minutes, still opens. Another server
	 * of the platform may have kept the value, and its clock can be slightly ahead of this one. The first moment lies
	 * four and a half minutes ahead, so the test fails if fewer than five minutes are allowed.
	 */
	@IsTest
	private static void shouldOpenAFirstMomentSlightlyLaterThanNow()
	{
		Blob key = UTIL_Crypto.generateEncryptionKey();
		ApiCall__c call = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, MASKED_TEXT);

		SVC_EncryptedValue.OpeningResult result =
				encryptAndOpen(call, call, Datetime.now().addMinutes(CLOCK_TOLERANCE_MINUTES).addSeconds(-SECONDS_INSIDE_CLOCK_TOLERANCE), key);

		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.OPENED, result.outcome, 'Expected a first moment less than five minutes ahead to open');
	}

	/**
	 * @description Tests that openKeptValue never throws. Each of these broken inputs answers unreadable:
	 * - no record, or no working field;
	 * - a blank encrypted text, or a text that is not encrypted;
	 * - a kept text with a part missing: the owner, the real text, the first moment or the masked-text hash;
	 * - a kept text with a part of the wrong kind: the real text or the first moment.
	 *
	 * Each forged kept text starts from one whole kept text that opens for the call, with one part changed. So each case
	 * fails only for its own reason. When an error caused the answer, the answer names the kind of error; otherwise it
	 * names none.
	 */
	@IsTest
	private static void shouldAnswerUnreadableAndNeverThrowForBrokenInput()
	{
		Blob key = UTIL_Crypto.generateEncryptionKey();
		ApiCall__c call = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, MASKED_TEXT);
		String encryptedText = SVC_EncryptedValue.encryptKeptValue(new SVC_EncryptedValue.KeptValue(call, HARD_REAL_TEXT, MASKED_TEXT, Datetime.now()), key);
		Map<String, Object> realTextOfTheWrongKind = newRawKeptText();
		realTextOfTheWrongKind.put(RAW_KEY_REAL_TEXT, new Map<String, Object> {RAW_KEY_REAL_TEXT => HARD_REAL_TEXT});
		Map<String, Object> firstMomentOfTheWrongKind = newRawKeptText();
		firstMomentOfTheWrongKind.put(RAW_KEY_FIRST_MOMENT, WRONG_KIND_TEXT);
		Map<String, Object> missingOwner = newRawKeptText();
		missingOwner.remove(RAW_KEY_OWNER);
		Map<String, Object> missingRealText = newRawKeptText();
		missingRealText.remove(RAW_KEY_REAL_TEXT);
		Map<String, Object> missingFirstMoment = newRawKeptText();
		missingFirstMoment.remove(RAW_KEY_FIRST_MOMENT);
		Map<String, Object> missingMaskedTextHash = newRawKeptText();
		missingMaskedTextHash.remove(RAW_KEY_MASKED_TEXT_HASH);

		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.OPENED,
				SVC_EncryptedValue.openKeptValue(encryptedText, call, ApiCall__c.RequestParameters__c, key).outcome,
				'Expected the encrypted text to open for its own call');
		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.OPENED,
				SVC_EncryptedValue.openKeptValue(forgeEncryptedText(newRawKeptText(), key), call, ApiCall__c.RequestParameters__c, key).outcome,
				'Expected a whole forged kept text to open, so each forged case below fails only for the part it changes');

		Map<String, SVC_EncryptedValue.OpeningResult> resultsByCase = new Map<String, SVC_EncryptedValue.OpeningResult>
		{
				'no record' => SVC_EncryptedValue.openKeptValue(encryptedText, null, ApiCall__c.RequestParameters__c, key),
				'no working field' => SVC_EncryptedValue.openKeptValue(encryptedText, call, null, key),
				'blank text' => SVC_EncryptedValue.openKeptValue(null, call, ApiCall__c.RequestParameters__c, key),
				'text that is not encrypted' => SVC_EncryptedValue.openKeptValue(NOT_ENCRYPTED_TEXT, call, ApiCall__c.RequestParameters__c, key),
				'a real text of the wrong kind' => openForged(realTextOfTheWrongKind, call, key),
				'a first moment of the wrong kind' => openForged(firstMomentOfTheWrongKind, call, key),
				'a missing owner' => openForged(missingOwner, call, key),
				'a missing real text' => openForged(missingRealText, call, key),
				'a missing first moment' => openForged(missingFirstMoment, call, key),
				'a missing masked-text hash' => openForged(missingMaskedTextHash, call, key)
		};

		for(String brokenCase : resultsByCase.keySet())
		{
			Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.UNREADABLE, resultsByCase.get(brokenCase).outcome, 'Expected ' + brokenCase + ' to be unreadable');
			Assert.isNull(resultsByCase.get(brokenCase).keptValue, 'Expected no kept value for ' + brokenCase);
		}
		Assert.areEqual(JSON_ERROR_TYPE_NAME, resultsByCase.get('a first moment of the wrong kind').failureTypeName,
				'Expected the answer to name the kind of error that made it unreadable');
		Assert.isNull(resultsByCase.get('blank text').failureTypeName, 'Expected no kind of error when no error made the answer unreadable');
	}

	/**
	 * @description Tests that an encrypted text whose check part was written in another way is refused, although its
	 * bytes are the same: a separator added at the end, the padding taken away, and a spare bit of the last character
	 * changed. The check covers only the first two parts, so only the shape check can catch these.
	 */
	@IsTest
	private static void shouldRefuseAnEncryptedTextOfAnUnusualShape()
	{
		Blob key = UTIL_Crypto.generateEncryptionKey();
		ApiCall__c call = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, MASKED_TEXT);
		String encryptedText = SVC_EncryptedValue.encryptKeptValue(new SVC_EncryptedValue.KeptValue(call, HARD_REAL_TEXT, MASKED_TEXT, Datetime.now()), key);
		Integer sparePosition = encryptedText.length() - 2;
		Integer spareValue = BASE64_ALPHABET.indexOf(encryptedText.substring(sparePosition, sparePosition + 1));
		String changedSpareBit = encryptedText.left(sparePosition) + BASE64_ALPHABET.substring(spareValue ^ 1, (spareValue ^ 1) + 1) + BASE64_PADDING;

		Assert.isTrue(encryptedText.endsWith(BASE64_PADDING), 'Expected the check part to end with one padding character');
		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.OPENED,
				SVC_EncryptedValue.openKeptValue(encryptedText, call, ApiCall__c.RequestParameters__c, key).outcome, 'Expected the encrypted text as written to open');

		Map<String, String> encryptedTextsByCase = new Map<String, String>
		{
				'a separator added at the end' => encryptedText + PART_SEPARATOR,
				'the padding taken away' => encryptedText.removeEnd(BASE64_PADDING),
				'a spare bit changed' => changedSpareBit
		};

		List<String> casesNotRefused = new List<String>();
		for(String unusualCase : encryptedTextsByCase.keySet())
		{
			SVC_EncryptedValue.OpeningResult result =
					SVC_EncryptedValue.openKeptValue(encryptedTextsByCase.get(unusualCase), call, ApiCall__c.RequestParameters__c, key);
			if(result.outcome != SVC_EncryptedValue.OpeningOutcome.UNREADABLE || result.keptValue != null)
			{
				casesNotRefused.add(unusualCase);
			}
		}

		Assert.isTrue(casesNotRefused.isEmpty(), 'Expected every unusual shape to be unreadable with no kept value, these were not: ' + casesNotRefused);
	}

	/**
	 * @description Tests that a kept value with no real text is refused when it is encrypted, so the bug shows at the
	 * save instead of later.
	 */
	@IsTest
	private static void shouldRefuseToEncryptAKeptValueWithoutARealText()
	{
		ApiCall__c call = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, MASKED_TEXT);
		SVC_EncryptedValue.KeptValue keptValue = new SVC_EncryptedValue.KeptValue(call, null, MASKED_TEXT, Datetime.now());

		try
		{
			SVC_EncryptedValue.encryptKeptValue(keptValue, UTIL_Crypto.generateEncryptionKey());
			Assert.fail('Expected a kept value without a real text to be refused');
		}
		catch(Exception error)
		{
			Assert.isInstanceOfType(error, IllegalArgumentException.class, 'Expected an IllegalArgumentException, got ' + error.getTypeName());
		}
	}

	/**
	 * @description Tests that a kept value with no first moment is refused when it is encrypted, so the bug shows at
	 * the save instead of later.
	 */
	@IsTest
	private static void shouldRefuseToEncryptAKeptValueWithoutAFirstMoment()
	{
		ApiCall__c call = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, MASKED_TEXT);
		SVC_EncryptedValue.KeptValue keptValue = new SVC_EncryptedValue.KeptValue(call, HARD_REAL_TEXT, MASKED_TEXT, null);

		try
		{
			SVC_EncryptedValue.encryptKeptValue(keptValue, UTIL_Crypto.generateEncryptionKey());
			Assert.fail('Expected a kept value without a first moment to be refused');
		}
		catch(Exception error)
		{
			Assert.isInstanceOfType(error, IllegalArgumentException.class, 'Expected an IllegalArgumentException, got ' + error.getTypeName());
		}
	}

	/**
	 * @description Tests that the text of an answer and of a kept value never shows a real text, so a log line or an
	 * error message that shows one of them cannot leak it.
	 */
	@IsTest
	private static void shouldKeepRealTextsOutOfTheTextOfAResult()
	{
		Blob key = UTIL_Crypto.generateEncryptionKey();
		ApiCall__c call = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, MASKED_TEXT);
		SVC_EncryptedValue.KeptValue keptValue = new SVC_EncryptedValue.KeptValue(call, DISTINCTIVE_REAL_TEXT, MASKED_TEXT, Datetime.now());

		SVC_EncryptedValue.OpeningResult result =
				SVC_EncryptedValue.openKeptValue(SVC_EncryptedValue.encryptKeptValue(keptValue, key), call, ApiCall__c.RequestParameters__c, key);

		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.OPENED, result.outcome, 'Expected the kept value to open');
		Map<String, String> descriptionsByWhat = new Map<String, String>
		{
				'the answer' => String.valueOf(result),
				'the opened kept value' => String.valueOf(result.keptValue),
				'the kept value before it was encrypted' => String.valueOf(keptValue)
		};
		for(String what : descriptionsByWhat.keySet())
		{
			Assert.isFalse(descriptionsByWhat.get(what).contains(DISTINCTIVE_REAL_TEXT), 'Expected the text of ' + what + ' to hold no real text: '
					+ descriptionsByWhat.get(what));
		}
		Assert.isTrue(String.valueOf(result).contains(SVC_EncryptedValue.OpeningOutcome.OPENED.name()), 'Expected the text of the answer to name its outcome');
	}

	/**
	 * @description Tests that the masked-text hash is a SHA-256 hash (64 hexadecimal characters), is the same each time
	 * for the same text, differs for another text, and exists for a blank masked text too: a missing text, an empty text
	 * and a text of only a space all give the same hash.
	 */
	@IsTest
	private static void shouldBuildTheMaskedTextHash()
	{
		String hash = SVC_EncryptedValue.buildMaskedTextHash(MASKED_TEXT);
		String emptyHash = SVC_EncryptedValue.buildMaskedTextHash(UTIL_String.EMPTY);

		Assert.areEqual(SHA256_HEXADECIMAL_LENGTH, hash.length(), 'Expected a SHA-256 hash in hexadecimal, got ' + hash);
		Assert.areEqual(UTIL_Crypto.generateSHA256Hash(MASKED_TEXT_HASH_PREFIX + MASKED_TEXT), hash,
				'Expected the SHA-256 hash of the prefix followed by the masked text, so a hash made by other code can be compared');
		Assert.areEqual(hash, SVC_EncryptedValue.buildMaskedTextHash(MASKED_TEXT), 'Expected the same text to give the same hash');
		Assert.areNotEqual(hash, SVC_EncryptedValue.buildMaskedTextHash(OTHER_MASKED_TEXT), 'Expected another text to give another hash');
		Assert.isNotNull(emptyHash, 'Expected a hash for an empty masked text');
		Assert.areEqual(emptyHash, SVC_EncryptedValue.buildMaskedTextHash(null), 'Expected a missing and an empty masked text to give the same hash');
		Assert.areEqual(emptyHash, SVC_EncryptedValue.buildMaskedTextHash(UTIL_String.SPACE), 'Expected a text of only a space to give the hash of the empty text');
	}

	/**
	 * @description Tests that a masked text with a space and a line end at its end gives the same hash as the same text
	 * without them. The platform removes that white space when it saves a long text field, so the masked text in memory
	 * and the masked text read back from the field must give the same hash. White space at the start (a tab and a space)
	 * is removed as well.
	 */
	@IsTest
	private static void shouldHashAMaskedTextWithoutTheWhiteSpaceAtItsStartAndEnd()
	{
		String hash = SVC_EncryptedValue.buildMaskedTextHash(MASKED_TEXT);

		Assert.areEqual(hash, SVC_EncryptedValue.buildMaskedTextHash(MASKED_TEXT + TRAILING_WHITE_SPACE),
				'Expected a masked text with white space at its end to give the hash of the same text without it');
		Assert.areEqual(hash, SVC_EncryptedValue.buildMaskedTextHash(LEADING_WHITE_SPACE + MASKED_TEXT),
				'Expected a masked text with a tab and a space at its start to give the hash of the same text without them');
	}

	/**
	 * @description Tests that encrypting and opening a value stays well inside the synchronous limits at every measured
	 * size, up to the largest real text whose encrypted text fits the Hidden Request Parameters field of an API call.
	 * That largest size is found by encrypting and measuring.
	 *
	 * Each encrypt and each open uses less than a tenth of the CPU time limit. The heap is measured once, for the
	 * largest size alone: from before the encrypted text is made to after it is opened, the encrypted text and the
	 * opened value together hold less than a tenth of the heap limit.
	 */
	@IsTest
	private static void shouldEncryptAndOpenWithinTheLimitsAtEverySize()
	{
		Blob key = UTIL_Crypto.generateEncryptionKey();
		ApiCall__c call = newCall(SERVICE_NAME, TRIGGERING_RECORD_VALUE, MASKED_TEXT);
		Integer largestLength = findLargestFittingRealTextLength(call, key);
		List<Integer> lengths = new List<Integer>(MEASURED_REAL_TEXT_LENGTHS);
		lengths.add(largestLength);
		Integer cpuBudget = UTIL_Limits.cpuTime().maximum() / CPU_LIMIT_SHARE;
		Integer heapBudget = UTIL_Limits.heapSize().maximum() / HEAP_LIMIT_SHARE;

		for(Integer length : lengths)
		{
			SVC_EncryptedValue.KeptValue keptValue = newKeptValueOfLength(call, length);
			Integer cpuBefore = UTIL_Limits.cpuTime().used();
			String encryptedText = SVC_EncryptedValue.encryptKeptValue(keptValue, key);
			Integer encryptCpu = UTIL_Limits.cpuTime().used() - cpuBefore;
			cpuBefore = UTIL_Limits.cpuTime().used();
			SVC_EncryptedValue.OpeningResult result = SVC_EncryptedValue.openKeptValue(encryptedText, call, ApiCall__c.RequestParameters__c, key);
			Integer openCpu = UTIL_Limits.cpuTime().used() - cpuBefore;

			Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.OPENED, result.outcome, 'Expected the kept value of length ' + length + ' to open');
			Assert.isTrue(encryptCpu < cpuBudget, 'Expected encrypting ' + length + ' characters to take under ' + cpuBudget + ' ms, took ' + encryptCpu);
			Assert.isTrue(openCpu < cpuBudget, 'Expected opening ' + length + ' characters to take under ' + cpuBudget + ' ms, took ' + openCpu);
		}

		SVC_EncryptedValue.KeptValue largest = newKeptValueOfLength(call, largestLength);
		Integer heapBefore = UTIL_Limits.heapSize().used();
		String largestEncryptedText = SVC_EncryptedValue.encryptKeptValue(largest, key);
		SVC_EncryptedValue.OpeningResult largestResult = SVC_EncryptedValue.openKeptValue(largestEncryptedText, call, ApiCall__c.RequestParameters__c, key);
		Integer heldBytes = UTIL_Limits.heapSize().used() - heapBefore;

		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.OPENED, largestResult.outcome, 'Expected the kept value of the largest size to open');
		Assert.isTrue(heldBytes < heapBudget, 'Expected the encrypted text and the opened value of the largest size to hold under ' + heapBudget
				+ ' bytes, held ' + heldBytes);
	}

	/**
	 * @description Tests that the same request always gets the same fingerprint, and another request another one: two
	 * payments for one order with different cards must not share a fingerprint.
	 */
	@IsTest
	private static void buildsTheSameFingerprintForTheSameRequest()
	{
		insertOrganizationKeyRow(EncodingUtil.base64Encode(UTIL_Crypto.generateEncryptionKey()));

		String fingerprint = SVC_EncryptedValue.buildRequestFingerprint(REQUEST_PARAMETERS);

		Assert.isNotNull(fingerprint, 'Expected a fingerprint when the org has a key');
		Assert.areEqual(fingerprint, SVC_EncryptedValue.buildRequestFingerprint(REQUEST_PARAMETERS), 'Expected the same request to give the same fingerprint');
		Assert.areNotEqual(fingerprint, SVC_EncryptedValue.buildRequestFingerprint(OTHER_REQUEST_PARAMETERS),
				'Expected a request that differs only in the hidden value to give another fingerprint');
	}

	/**
	 * @description Tests that the fingerprint is neither the plain hash of the text nor the plain hash of its masked
	 * text, which anyone could make, nor the keyed hash of the text without FINGERPRINT_PREFIX in front.
	 */
	@IsTest
	private static void shouldNotBuildThePlainHashOfTheTextOrTheMaskAsTheFingerprint()
	{
		Blob key = UTIL_Crypto.generateEncryptionKey();
		insertOrganizationKeyRow(EncodingUtil.base64Encode(key));
		Integer length = SEL_ApiIssue.REQUEST_PARAMETERS_HASH_LENGTH;

		String fingerprint = SVC_EncryptedValue.buildRequestFingerprint(REQUEST_PARAMETERS);

		Assert.areNotEqual(UTIL_Crypto.generateMD5Hash(REQUEST_PARAMETERS), fingerprint, 'Expected not the plain MD5 hash of the text');
		Assert.areNotEqual(UTIL_Crypto.generateSHA256Hash(REQUEST_PARAMETERS).left(length), fingerprint, 'Expected not the plain SHA-256 hash of the text');
		Assert.areNotEqual(UTIL_Crypto.generateMD5Hash(MASKED_REQUEST_PARAMETERS), fingerprint, 'Expected not the plain MD5 hash of the masked text');
		Assert.areNotEqual(UTIL_Crypto.generateKeyedSHA256Hash(key, REQUEST_PARAMETERS).left(length), fingerprint,
				'Expected not the keyed hash of the text without the fixed text in front');
	}

	/**
	 * @description Tests that the fingerprint is the keyed hash of FINGERPRINT_PREFIX and the text made with the org's
	 * key, and that another key gives another fingerprint, so nobody without the org's key can make it.
	 */
	@IsTest
	private static void shouldChangeTheFingerprintWithTheKey()
	{
		Blob key = UTIL_Crypto.generateEncryptionKey();
		insertOrganizationKeyRow(EncodingUtil.base64Encode(key));
		Integer length = SEL_ApiIssue.REQUEST_PARAMETERS_HASH_LENGTH;

		String fingerprint = SVC_EncryptedValue.buildRequestFingerprint(REQUEST_PARAMETERS);

		Assert.areEqual(UTIL_Crypto.generateKeyedSHA256Hash(key, SVC_EncryptedValue.FINGERPRINT_PREFIX + REQUEST_PARAMETERS).left(length), fingerprint,
				'Expected the keyed hash of the fixed text and the request, made with the org key');
		Assert.areNotEqual(UTIL_Crypto.generateKeyedSHA256Hash(UTIL_Crypto.generateEncryptionKey(), SVC_EncryptedValue.FINGERPRINT_PREFIX + REQUEST_PARAMETERS)
				.left(length), fingerprint, 'Expected another key to give another fingerprint');
	}

	/**
	 * @description Tests that the text is trimmed before its fingerprint is made, because the platform trims a saved
	 * field, that the fingerprint fills the Request Parameters Hash field of an API issue exactly, and that a blank text
	 * gives no fingerprint.
	 */
	@IsTest
	private static void shouldTrimTheTextAndFitTheFingerprintInTheField()
	{
		insertOrganizationKeyRow(EncodingUtil.base64Encode(UTIL_Crypto.generateEncryptionKey()));

		String fingerprint = SVC_EncryptedValue.buildRequestFingerprint(REQUEST_PARAMETERS);

		Assert.areEqual(fingerprint, SVC_EncryptedValue.buildRequestFingerprint(LEADING_WHITE_SPACE + REQUEST_PARAMETERS + TRAILING_WHITE_SPACE),
				'Expected white space at the start and the end not to change the fingerprint');
		Assert.areEqual(SEL_ApiIssue.REQUEST_PARAMETERS_HASH_LENGTH, fingerprint.length(), 'Expected the fingerprint to fill the field exactly');
		Assert.isNull(SVC_EncryptedValue.buildRequestFingerprint(UTIL_String.SPACE), 'Expected no fingerprint for a blank text');
	}

	/**
	 * @description Tests that no fingerprint is made when the org has no key, or when its key row holds no usable key,
	 * and that making a fingerprint never saves a key row.
	 */
	@IsTest
	private static void buildsNoFingerprintWithoutAKey()
	{
		Integer writesBefore = UTIL_Limits.dmlStatements().used();
		String withoutARow = SVC_EncryptedValue.buildRequestFingerprint(REQUEST_PARAMETERS);
		Integer writesAfter = UTIL_Limits.dmlStatements().used();

		Assert.isNull(withoutARow, 'Expected no fingerprint when the org has no key row');
		Assert.areEqual(writesBefore, writesAfter, 'Expected making a fingerprint never to save a key row');
	}

	/**
	 * @description Tests that a key row holding no usable key gives no fingerprint.
	 */
	@IsTest
	private static void buildsNoFingerprintWithAnUnusableKey()
	{
		insertOrganizationKeyRow(ENCODED_KEY_OF_WRONG_LENGTH);

		Assert.isNull(SVC_EncryptedValue.buildRequestFingerprint(REQUEST_PARAMETERS), 'Expected no fingerprint when the key row holds no usable key');
	}

	/**
	 * @description Tests that an org with no key row pays one query in a transaction, however many fingerprints it
	 * makes: the answer "no key row" is kept in memory. A fingerprint is asked for on every successful call, so this
	 * keeps the cost to an org that never kept a value at one query.
	 */
	@IsTest
	private static void readsAMissingKeyRowOnlyOnce()
	{
		Integer queriesBefore = UTIL_Limits.soqlQueries().used();
		String first = SVC_EncryptedValue.buildRequestFingerprint(REQUEST_PARAMETERS);
		String second = SVC_EncryptedValue.buildRequestFingerprint(OTHER_REQUEST_PARAMETERS);
		Integer queries = UTIL_Limits.soqlQueries().used() - queriesBefore;

		Assert.isNull(first, 'Expected no first fingerprint without a key row');
		Assert.isNull(second, 'Expected no second fingerprint without a key row');
		Assert.areEqual(QUERIES_FOR_TWO_READS_OF_A_HELD_ANSWER, queries, 'Expected one query for two fingerprints when the org has no key row');
	}

	/**
	 * @description Tests that the answer "no key row" kept in memory is let go once this transaction makes a key: a
	 * fingerprint asked for before the key was made is null, and one asked for after it is made with the new key.
	 */
	@IsTest
	private static void findsTheKeyThisTransactionMade()
	{
		String before = SVC_EncryptedValue.buildRequestFingerprint(REQUEST_PARAMETERS);
		Blob key = SVC_EncryptedValue.readOrCreateKey();

		String after = SVC_EncryptedValue.buildRequestFingerprint(REQUEST_PARAMETERS);

		Assert.isNull(before, 'Expected no fingerprint before the key was made');
		Assert.isNotNull(key, 'Expected the key to be made');
		Assert.areEqual(UTIL_Crypto.generateKeyedSHA256Hash(key, SVC_EncryptedValue.FINGERPRINT_PREFIX + REQUEST_PARAMETERS)
				.left(SEL_ApiIssue.REQUEST_PARAMETERS_HASH_LENGTH), after, 'Expected the fingerprint made with the key this transaction made');
	}

	/**
	 * @description Tests that reading the key when the org has none answers null and saves nothing. Only
	 * readOrCreateKey may make a key; readKey is used where a save is not allowed, such as just before a callout.
	 */
	@IsTest
	private static void shouldReturnNoKeyWhenNoneExistsAndNeverCreateOne()
	{
		Test.startTest();
		Integer writesBefore = UTIL_Limits.dmlStatements().used();
		Blob key = SVC_EncryptedValue.readKey();
		Integer writesAfter = UTIL_Limits.dmlStatements().used();
		Test.stopTest();

		Assert.isNull(key, 'Expected no key when the org has no key row');
		Assert.areEqual(writesBefore, writesAfter, 'Expected readKey to save no key row');
	}

	/**
	 * @description Tests that the first call makes one 256-bit key, saves it in the org-level row, and that a later
	 * read, which asks the database again, gives the same key. This is the key every kept value of the org is encrypted
	 * with.
	 */
	@IsTest
	private static void shouldCreateOneKeyAndReadItBackFromTheDatabase()
	{
		Test.startTest();
		Blob createdKey = SVC_EncryptedValue.readOrCreateKey();
		Blob readKey = SVC_EncryptedValue.readKey();
		Test.stopTest();

		Assert.isNotNull(createdKey, 'Expected a key to be made when the org has none');
		Assert.areEqual(KEY_LENGTH_IN_BYTES, createdKey.size(), 'Expected a 256-bit key');
		Assert.isNotNull(readKey, 'Expected the key to be read back');
		Assert.areEqual(EncodingUtil.base64Encode(createdKey), EncodingUtil.base64Encode(readKey), 'Expected the read to give the key that was made');
	}

	/**
	 * @description Tests that a second call finds the key the first call made and saves no second key. A save that
	 * needs a key twice must encrypt with one key.
	 */
	@IsTest
	private static void shouldReturnTheSameKeyOnASecondCall()
	{
		Test.startTest();
		Blob firstKey = SVC_EncryptedValue.readOrCreateKey();
		Integer writesBefore = UTIL_Limits.dmlStatements().used();
		Blob secondKey = SVC_EncryptedValue.readOrCreateKey();
		Integer writesAfter = UTIL_Limits.dmlStatements().used();
		Test.stopTest();

		Assert.isNotNull(firstKey, 'Expected a key from the first call');
		Assert.areEqual(EncodingUtil.base64Encode(firstKey), EncodingUtil.base64Encode(secondKey), 'Expected the second call to give the same key');
		Assert.areEqual(writesBefore, writesAfter, 'Expected the second call to save nothing');
	}

	/**
	 * @description Tests that after this transaction made the key, every read asks the database again. A key made in
	 * this transaction disappears if the transaction is rolled back, so keeping it in memory could encrypt a value with a
	 * key that no longer exists. The test counts the queries: each read after the key was made adds one.
	 */
	@IsTest
	private static void shouldReadTheRowAgainWhenThisTransactionMadeTheKey()
	{
		Test.startTest();
		SVC_EncryptedValue.readOrCreateKey();
		Integer queriesAfterCreate = UTIL_Limits.soqlQueries().used();
		Blob firstReadKey = SVC_EncryptedValue.readKey();
		Integer queriesAfterFirstRead = UTIL_Limits.soqlQueries().used();
		Blob secondReadKey = SVC_EncryptedValue.readKey();
		Integer queriesAfterSecondRead = UTIL_Limits.soqlQueries().used();
		Test.stopTest();

		Assert.isNotNull(firstReadKey, 'Expected the first read to find the key');
		Assert.isNotNull(secondReadKey, 'Expected the second read to find the key');
		Assert.isTrue(queriesAfterFirstRead > queriesAfterCreate, 'Expected the first read after the key was made to query the row');
		Assert.isTrue(queriesAfterSecondRead > queriesAfterFirstRead, 'Expected the second read after the key was made to query the row again');
	}

	/**
	 * @description Tests that the org-level key row is read, and that a key this transaction did not make is kept in
	 * memory after the first read. Such a key was saved before, so a rollback of this transaction cannot remove it, and
	 * two reads cost one query.
	 */
	@IsTest
	private static void shouldHoldAKeyMadeByAnEarlierTransaction()
	{
		String encodedKey = EncodingUtil.base64Encode(UTIL_Crypto.generateEncryptionKey());
		insertOrganizationKeyRow(encodedKey);

		Test.startTest();
		Integer queriesBefore = UTIL_Limits.soqlQueries().used();
		Blob firstReadKey = SVC_EncryptedValue.readKey();
		Blob secondReadKey = SVC_EncryptedValue.readKey();
		Integer queriesAfter = UTIL_Limits.soqlQueries().used();
		Test.stopTest();

		Assert.areEqual(encodedKey, EncodingUtil.base64Encode(firstReadKey), 'Expected the first read to give the key of the org-level row');
		Assert.areEqual(encodedKey, EncodingUtil.base64Encode(secondReadKey), 'Expected the second read to give the saved key');
		Assert.areEqual(QUERIES_FOR_TWO_READS_OF_A_HELD_ANSWER, queriesAfter - queriesBefore, 'Expected two reads of a saved key to cost one query');
	}

	/**
	 * @description Tests what happens when another save makes the key between this call's read and its insert. The
	 * first read is answered as "no row", while the row is really there. The insert is then refused as a duplicate,
	 * which is expected, and the call reads the row again and gives the key that is there.
	 */
	@IsTest
	private static void shouldEndWithOneKeyWhenTheInsertFindsAKeyAlreadyThere()
	{
		String encodedKey = EncodingUtil.base64Encode(UTIL_Crypto.generateEncryptionKey());
		insertOrganizationKeyRow(encodedKey);
		TST_Mock.registerNext(EncryptionKey__c.SObjectType, new List<SObject>());

		Test.startTest();
		Blob key = SVC_EncryptedValue.readOrCreateKey();
		Test.stopTest();

		Assert.isNotNull(key, 'Expected the key that the other save made');
		Assert.areEqual(encodedKey, EncodingUtil.base64Encode(key), 'Expected the key read from the row, not the key this call tried to insert');
	}

	/**
	 * @description Tests that a row whose text is not a 256-bit key gives no key, and that one warning is logged
	 * without the row's text. A value is then masked instead of being encrypted with a broken key.
	 */
	@IsTest
	private static void shouldReturnNoKeyWhenTheRowCannotBeRead()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		insertOrganizationKeyRow(ENCODED_KEY_OF_WRONG_LENGTH);

		Test.startTest();
		Blob key = SVC_EncryptedValue.readKey();
		Test.stopTest();

		Assert.isNull(key, 'Expected no key when the row does not hold a 256-bit key');

		List<LogEntry__c> warnings = findWarnings();
		Assert.areEqual(1, warnings.size(), 'Expected one warning about the unreadable key');
		Assert.isFalse(warnings[0].Message__c.contains(ENCODED_KEY_OF_WRONG_LENGTH), 'Expected the warning not to hold the row text');
	}

	/**
	 * @description Tests that a row whose text is not Base64 at all gives no key, and that one warning is logged
	 * without the row's text.
	 */
	@IsTest
	private static void shouldReturnNoKeyWhenTheRowTextIsNotBase64()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		insertOrganizationKeyRow(TEXT_THAT_IS_NOT_BASE64);

		Test.startTest();
		Blob key = SVC_EncryptedValue.readKey();
		Test.stopTest();

		Assert.isNull(key, 'Expected no key when the row text is not Base64');

		List<LogEntry__c> warnings = findWarnings();
		Assert.areEqual(1, warnings.size(), 'Expected one warning about the unreadable key');
		Assert.isFalse(warnings[0].Message__c.contains(TEXT_THAT_IS_NOT_BASE64), 'Expected the warning not to hold the row text');
	}

	/**
	 * @description Tests what happens when another save inserts a broken key row between this call's read and its
	 * insert. The first read is answered as "no row". The insert is refused as a duplicate, and the row read again holds
	 * text that is not Base64. The call gives no key, does not fail, and logs one warning without the row's text.
	 */
	@IsTest
	private static void shouldReturnNoKeyWhenTheRowFoundAfterTheInsertIsNotBase64()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		insertOrganizationKeyRow(TEXT_THAT_IS_NOT_BASE64);
		TST_Mock.registerNext(EncryptionKey__c.SObjectType, new List<SObject>());

		Test.startTest();
		Blob key = SVC_EncryptedValue.readOrCreateKey();
		Test.stopTest();

		Assert.isNull(key, 'Expected no key when the row read after the insert is not Base64');

		List<LogEntry__c> warnings = findWarnings();
		Assert.areEqual(1, warnings.size(), 'Expected one warning about the key');
		Assert.isFalse(warnings[0].Message__c.contains(TEXT_THAT_IS_NOT_BASE64), 'Expected the warning not to hold the row text');
	}

	/**
	 * @description Tests that a row with blank key text gives no key, no new key, and one warning. The row is there,
	 * so the org already has a key row, and a second row must not be inserted.
	 */
	@IsTest
	private static void shouldWarnOnceWhenTheKeyRowIsBlank()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		insertOrganizationKeyRow(BLANK_KEY_TEXT);

		Test.startTest();
		Blob key = SVC_EncryptedValue.readOrCreateKey();
		Test.stopTest();

		Assert.isNull(key, 'Expected no key when the row text is blank');
		Assert.areEqual(1, findWarnings().size(), 'Expected one warning about the blank key row');
	}

	/**
	 * @description Tests that readOrCreateKey inserts nothing when a key row exists but does not hold a usable key.
	 * A new key is made only when the org has no key row at all. Replacing a broken key would make the values kept with
	 * it impossible to open, so the method answers null and saves nothing.
	 */
	@IsTest
	private static void shouldNeverInsertAKeyWhenTheRowIsUnusable()
	{
		insertOrganizationKeyRow(ENCODED_KEY_OF_WRONG_LENGTH);

		Test.startTest();
		Integer writesBefore = UTIL_Limits.dmlStatements().used();
		Blob key = SVC_EncryptedValue.readOrCreateKey();
		Integer writesAfter = UTIL_Limits.dmlStatements().used();
		Test.stopTest();

		Assert.isNull(key, 'Expected no key when the row does not hold a 256-bit key');
		Assert.areEqual(0, writesAfter - writesBefore, 'Expected no save when a key row already exists');
	}

	/**
	 * @description Tests that a user with almost no access gets the org's key. The key is read in system mode (field
	 * and object permissions are not checked), so the framework finds the key whoever saves the record that needs it.
	 */
	@IsTest
	private static void shouldReadTheKeyForAUserWithNoAccess()
	{
		String encodedKey = EncodingUtil.base64Encode(UTIL_Crypto.generateEncryptionKey());
		insertOrganizationKeyRow(encodedKey);
		User userWithNoAccess = TST_Factory.insertUser(SEL_Profile.PROFILE_MINIMUM_ACCESS);
		Blob key;

		Test.startTest();
		System.runAs(userWithNoAccess)
		{
			key = SVC_EncryptedValue.readKey();
		}
		Test.stopTest();

		Assert.isNotNull(key, 'Expected a user with no access to get the key');
		Assert.areEqual(encodedKey, EncodingUtil.base64Encode(key), 'Expected the key the row holds');
	}

	/**
	 * @description Tests that a user with almost no access makes the org's key when the org has none. The key row is
	 * inserted in system mode (field and object permissions are not checked), so the first save that needs a key can
	 * make it, whoever runs that save. A later read, which asks the database again, finds the same key.
	 */
	@IsTest
	private static void shouldCreateTheKeyForAUserWithNoAccess()
	{
		User userWithNoAccess = TST_Factory.insertUser(SEL_Profile.PROFILE_MINIMUM_ACCESS);
		Blob key;

		Test.startTest();
		System.runAs(userWithNoAccess)
		{
			key = SVC_EncryptedValue.readOrCreateKey();
		}
		Test.stopTest();

		Assert.isNotNull(key, 'Expected a user with no access to make the key');
		Assert.areEqual(KEY_LENGTH_IN_BYTES, key.size(), 'Expected a 256-bit key');
		Assert.areEqual(EncodingUtil.base64Encode(key), EncodingUtil.base64Encode(SVC_EncryptedValue.readKey()), 'Expected the row to hold the key that was made');
	}

	/**
	 * @description Tests that key rows that belong to a profile or to a user, not to the whole org, are not used as the
	 * org's key. Only the org-level row holds the key.
	 */
	@IsTest
	private static void shouldIgnoreKeyRowsThatBelongToAProfileOrAUser()
	{
		TST_Builder.of(EncryptionKey__c.SObjectType)
				.withOverride(EncryptionKey__c.SetupOwnerId, UserInfo.getUserId())
				.withOverride(EncryptionKey__c.EncodedKey__c, EncodingUtil.base64Encode(UTIL_Crypto.generateEncryptionKey()))
				.build();
		TST_Builder.of(EncryptionKey__c.SObjectType)
				.withOverride(EncryptionKey__c.SetupOwnerId, UserInfo.getProfileId())
				.withOverride(EncryptionKey__c.EncodedKey__c, EncodingUtil.base64Encode(UTIL_Crypto.generateEncryptionKey()))
				.build();

		Test.startTest();
		Blob key = SVC_EncryptedValue.readKey();
		Test.stopTest();

		Assert.isNull(key, 'Expected rows that belong to a profile or a user not to be read as the org key');
	}

	/**
	 * @description Tests that a call gives no key, and does not fail, when the setting cannot be read at all. The
	 * values the save wanted to keep are then masked, and the save itself goes on. The call logs one warning, which
	 * names the error type but never repeats the error's message, and it tries no insert after the failed read.
	 */
	@IsTest
	private static void shouldReturnNoKeyWhenTheSettingCannotBeRead()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		QueryException readFailure = new QueryException(ERROR_MESSAGE_THAT_MUST_NOT_BE_LOGGED);
		TST_Mock.throwsException(EncryptionKey__c.SObjectType, readFailure);

		Test.startTest();
		Blob key = SVC_EncryptedValue.readOrCreateKey();
		Test.stopTest();

		Assert.isNull(key, 'Expected no key when the setting cannot be read');

		List<LogEntry__c> warnings = findWarnings();
		Assert.areEqual(1, warnings.size(), 'Expected one warning, for the failed read only');
		Assert.isTrue(warnings[0].Message__c.contains(readFailure.getTypeName()), 'Expected the warning to name the error type');
		Assert.isFalse(warnings[0].Message__c.contains(ERROR_MESSAGE_THAT_MUST_NOT_BE_LOGGED), 'Expected the warning not to repeat the error message');
	}

	/**
	 * @description Tests that a new outbound call in which a rule hid a value is saved with the mask in its request
	 * parameters, says Encrypted, and keeps the parameters as they arrived, whole, in its encrypted field. It holds for a
	 * JSON rule, which hides the value under a key, and for a rule that hides a pattern anywhere in the text.
	 */
	@IsTest
	private static void keepsTheArrivingParametersOfANewCall()
	{
		registerRule(ApiCall__c.RequestParameters__c, JSON_RULE_NAME, SEL_MaskingRule.MODE_JSON_KEY, CARD_KEY_PATTERN);
		registerRule(ApiCall__c.RequestParameters__c, CARD_RULE_NAME, SEL_MaskingRule.MODE_REGEX, CARD_PATTERN);

		SObject hiddenByTheJsonRule = saveAndReadBack(newOutboundCall(PARAMETERS_FOR_THE_JSON_RULE));
		SObject hiddenByTheCardRule = saveAndReadBack(newOutboundCall(PARAMETERS_FOR_THE_CARD_RULE));

		Assert.isFalse(((String)hiddenByTheJsonRule.get(ApiCall__c.RequestParameters__c)).contains('SECRET-CODE-77'),
				'Expected the JSON rule to hide the value in the call\'s parameters');
		Assert.isFalse(((String)hiddenByTheCardRule.get(ApiCall__c.RequestParameters__c)).contains(CARD_NUMBER),
				'Expected the card rule to hide the card number in the call\'s parameters');
		assertKept(hiddenByTheJsonRule, PARAMETERS_FOR_THE_JSON_RULE, 'the call whose value the JSON rule hid');
		assertKept(hiddenByTheCardRule, PARAMETERS_FOR_THE_CARD_RULE, 'the call whose value the card rule hid');
	}

	/**
	 * @description Tests that a call saved already Completed, at its end, is only masked: the work is done, so nothing
	 * will read the real value again. Nothing is kept, so the org gets no key either.
	 */
	@IsTest
	private static void masksACallSavedAlreadyCompleted()
	{
		registerCardRule(ApiCall__c.RequestParameters__c);
		ApiCall__c call = newOutboundCall(REQUEST_PARAMETERS);
		call.Status__c = SEL_ApiCall.STATUS_COMPLETED;

		assertOnlyMasked(saveAndReadBack(call), 'a call saved already Completed');
		Assert.isNull(SVC_EncryptedValue.readKey(), 'Expected no key to be made, because nothing was kept');
	}

	/**
	 * @description Tests that an inbound call and an inbound issue are only masked. The framework never sends an inbound
	 * request again from its parameters, so nothing is kept for it.
	 */
	@IsTest
	private static void masksAnInboundCall()
	{
		registerCardRule(ApiCall__c.RequestParameters__c);
		registerCardRule(ApiIssue__c.RequestParameters__c);
		ApiCall__c call = newOutboundCall(REQUEST_PARAMETERS);
		call.Direction__c = SEL_ApiCall.TYPE_INBOUND;
		ApiIssue__c issue = newOutboundIssue(REQUEST_PARAMETERS);
		issue.Direction__c = SEL_ApiIssue.DIRECTION_INBOUND;

		assertOnlyMasked(saveAndReadBack(call), 'an inbound call');
		assertOnlyMasked(saveAndReadBack(issue), 'an inbound issue');
	}

	/**
	 * @description Tests that a call whose parameters fit their own field, but whose encrypted text would not fit the
	 * encrypted field, is only masked. The size is found by encrypting and measuring, and the save does not fail.
	 */
	@IsTest
	private static void masksATextTooLongToKeep()
	{
		registerCardRule(ApiCall__c.RequestParameters__c);
		String longParameters = FILL_CHARACTER.repeat(LENGTH_OF_A_TEXT_TOO_LONG_TO_KEEP) + UTIL_String.SPACE + CARD_NUMBER;

		SObject stored = saveAndReadBack(newOutboundCall(longParameters));

		Assert.isFalse(((String)stored.get(ApiCall__c.RequestParameters__c)).contains(CARD_NUMBER), 'Expected the card number in the long parameters to be hidden');
		assertOnlyMasked(stored, 'a call whose encrypted text would not fit');
	}

	/**
	 * @description Tests that a call whose handler masked the parameters in memory before the save is only masked. The
	 * handler set Masked on the call before it was saved, so the save keeps nothing: the text it gets is already a mask.
	 * The call is a first send from memory, through the dispatcher. The handler masks the parameters in memory only when
	 * they are longer than their field, so the parameter is that long.
	 */
	@IsTest
	private static void masksAPayloadMaskedBeforeTheSave()
	{
		registerCardRule(ApiCall__c.RequestParameters__c);
		String serviceName = KeptValueTestOutbound.class.getName();
		TST_Factory.newOutboundApiSetting(serviceName, null);
		API_MockFactory.forService(serviceName).body(EMPTY_RESPONSE_BODY).statusCode(API_Base.HTTP_OK).register();
		String parameterValue = CARD_NUMBER + UTIL_String.SPACE + FILL_CHARACTER.repeat(LENGTH_OF_PARAMETERS_LONGER_THAN_THEIR_FIELD);
		ApiCall__c call = TST_Factory.newOutboundApiCall(serviceName, UserInfo.getUserId(), new Map<String, String> {PARAMETER_NAME => parameterValue});

		Test.startTest();
		API_Base handler = API_Dispatcher.execute(call);
		Test.stopTest();

		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED, handler.apiCall.ReusableDataProtection__c,
				'Expected the handler to set Masked on the call before the save');
		SObject stored = readStored(handler.apiCall);
		Assert.isFalse(((String)stored.get(ApiCall__c.RequestParameters__c)).contains(CARD_NUMBER), 'Expected the card number in the stored parameters to be hidden');
		assertOnlyMasked(stored, 'a call masked by its handler before the save');
	}

	/**
	 * @description Tests that a call is only masked when the switch that keeps hidden values is off and the call has
	 * nothing kept yet.
	 */
	@IsTest
	private static void masksWhenTheSwitchIsOffAndNothingIsKept()
	{
		registerCardRule(ApiCall__c.RequestParameters__c);
		TST_Factory.newDisabledFeatureFlag(SVC_EncryptedValue.FLAG_KEEP_HIDDEN_VALUES_FOR_REUSE);

		assertOnlyMasked(saveAndReadBack(newOutboundCall(REQUEST_PARAMETERS)), 'a call saved with the switch off');
	}

	/**
	 * @description Tests that a call is only masked, and its save does not fail, when the encryption key cannot be read.
	 */
	@IsTest
	private static void masksWhenTheKeyCannotBeRead()
	{
		registerCardRule(ApiCall__c.RequestParameters__c);
		TST_Mock.throwsException(EncryptionKey__c.SObjectType, new QueryException(ERROR_MESSAGE_THAT_MUST_NOT_BE_LOGGED));

		SObject stored = saveAndReadBack(newOutboundCall(REQUEST_PARAMETERS));

		TST_Mock.clear(EncryptionKey__c.SObjectType);
		assertOnlyMasked(stored, 'a call saved while the key cannot be read');
	}

	/**
	 * @description Tests the copies the framework makes, which arrive as new records that already say Encrypted. A copy
	 * on which no rule fires is saved as it came, and its kept value still opens. A copy whose own rule fires on its text
	 * keeps nothing, because that text is already a mask: it says Masked and its encrypted field is emptied.
	 */
	@IsTest
	private static void keepsNothingInACopyArrivingEncrypted()
	{
		registerCardRule(ApiIssue__c.RequestParameters__c);
		ApiIssue__c copyNoRuleFiresOn = newOutboundIssue(MASKED_REQUEST_PARAMETERS);
		makeKeptCopy(copyNoRuleFiresOn, REQUEST_PARAMETERS, Datetime.now());
		ApiIssue__c copyItsRuleFiresOn = newOutboundIssue(PARAMETERS_FOR_THE_CARD_RULE);
		makeKeptCopy(copyItsRuleFiresOn, REQUEST_PARAMETERS, Datetime.now());

		SObject storedAsItCame = saveAndReadBack(copyNoRuleFiresOn);
		SObject storedMasked = saveAndReadBack(copyItsRuleFiresOn);

		assertKept(storedAsItCame, REQUEST_PARAMETERS, 'a copy on which no rule fires');
		Assert.isFalse(((String)storedMasked.get(ApiIssue__c.RequestParameters__c)).contains(CARD_NUMBER), 'Expected the rule of the copy to hide the card number');
		assertOnlyMasked(storedMasked, 'a copy whose own rule fires on its text');
	}

	/**
	 * @description Tests that a stored call that says Masked stays Masked, with an empty encrypted field, when a rule
	 * fires on it again. The status only moves forward, and the real value of a masked record is gone.
	 *
	 * The second save brings a blank status, so it is the save putting Masked back, before the masking step, that stops
	 * the value being kept.
	 */
	@IsTest
	private static void keepsAStoredMaskedRecordMasked()
	{
		registerCardRule(ApiCall__c.RequestParameters__c);
		ApiCall__c call = newOutboundCall(MASKED_REQUEST_PARAMETERS);
		call.ReusableDataProtection__c = UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED;
		saveRecord(call);

		call.RequestParameters__c = CHANGED_REQUEST_PARAMETERS;
		call.ReusableDataProtection__c = null;
		SObject stored = saveAndReadBack(call);

		Assert.areEqual(MASKED_REQUEST_PARAMETERS, stored.get(ApiCall__c.RequestParameters__c), 'Expected the rule to hide the card number again');
		assertOnlyMasked(stored, 'a stored Masked call on which a rule fires again');
	}

	/**
	 * @description Tests that the issue of a Masked call stays Masked, with an empty encrypted field, when its own rule
	 * fires again on the text it was given. The issue arrives saying Masked, so its text is a mask, and keeping it would
	 * let a Retry send the mask as the real value.
	 */
	@IsTest
	private static void keepsTheIssueOfAMaskedCallMaskedWhenARuleFiresAgain()
	{
		registerCardRule(ApiIssue__c.RequestParameters__c);
		ApiIssue__c issue = newOutboundIssue(PARAMETERS_FOR_THE_CARD_RULE);
		issue.ReusableDataProtection__c = UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED;

		SObject stored = saveAndReadBack(issue);

		Assert.isFalse(((String)stored.get(ApiIssue__c.RequestParameters__c)).contains(CARD_NUMBER), 'Expected the rule to hide the card number in the issue');
		assertOnlyMasked(stored, 'the issue of a Masked call');
	}

	/**
	 * @description Tests that a run whose two contexts both hold a hidden value keeps only its context, the one the next
	 * step reads. The first context is masked in the same save, and that does not turn the run back to Masked.
	 */
	@IsTest
	private static void keepsOnlyTheContextOfARun()
	{
		registerCardRule(AsyncChainExecution__c.ContextData__c);
		registerCardRule(AsyncChainExecution__c.InitialContextData__c);
		AsyncChainExecution__c run = newRun(CONTEXT_WITH_A_CARD);
		run.InitialContextData__c = CONTEXT_WITH_A_CARD;

		SObject stored = saveAndReadBack(run);

		Assert.isFalse(((String)stored.get(AsyncChainExecution__c.InitialContextData__c)).contains(CARD_NUMBER), 'Expected the first context to be masked');
		assertKept(stored, CONTEXT_WITH_A_CARD, 'a run whose two contexts hold a hidden value');
	}

	/**
	 * @description Tests that a run whose value is hidden only in its first context is only masked. Only the context the
	 * next step reads is ever kept.
	 */
	@IsTest
	private static void masksARunHiddenOnlyInItsFirstContext()
	{
		registerCardRule(AsyncChainExecution__c.ContextData__c);
		registerCardRule(AsyncChainExecution__c.InitialContextData__c);
		AsyncChainExecution__c run = newRun(CONTEXT_OF_THE_FIRST_STEP);
		run.InitialContextData__c = CONTEXT_WITH_A_CARD;

		assertOnlyMasked(saveAndReadBack(run), 'a run hidden only in its first context');
	}

	/**
	 * @description Tests that an issue that arrives with real parameters and a plain hash of them, and in which a rule
	 * hides a value, is saved with the keyed fingerprint of the parameters as they arrived. Anyone could make the plain
	 * hash and test a guess against it; the keyed one needs the org's key.
	 */
	@IsTest
	private static void writesTheKeyedFingerprintOnAKeptIssue()
	{
		registerCardRule(ApiIssue__c.RequestParameters__c);
		ApiIssue__c issue = newOutboundIssue(REQUEST_PARAMETERS);
		issue.RequestParametersHash__c = UTIL_Crypto.generateMD5Hash(REQUEST_PARAMETERS);

		SObject stored = saveAndReadBack(issue);

		assertKept(stored, REQUEST_PARAMETERS, 'an issue that arrived with real parameters');
		Assert.areEqual(SVC_EncryptedValue.buildRequestFingerprint(REQUEST_PARAMETERS), stored.get(ApiIssue__c.RequestParametersHash__c),
				'Expected the keyed fingerprint of the parameters as they arrived, in place of the plain hash');
	}

	/**
	 * @description Tests that a kept call in which a rule hides a new value at a later save keeps the new text, and
	 * keeps the first moment of the old kept value, so its period does not start again.
	 */
	@IsTest
	private static void reKeepsWithTheFirstMomentKept()
	{
		registerCardRule(ApiCall__c.RequestParameters__c);
		Datetime firstMoment = Datetime.now().addDays(-DAYS_SINCE_THE_FIRST_MOMENT);
		ApiCall__c call = newOutboundCall(MASKED_REQUEST_PARAMETERS);
		makeKeptCopy(call, REQUEST_PARAMETERS, firstMoment);
		saveRecord(call);

		call.RequestParameters__c = CHANGED_REQUEST_PARAMETERS;
		SVC_EncryptedValue.OpeningResult result = assertKept(saveAndReadBack(call), CHANGED_REQUEST_PARAMETERS, 'a call kept again at a later save');

		Assert.areEqual(firstMoment, result.keptValue.firstMoment, 'Expected the first moment of the old kept value');
	}

	/**
	 * @description Tests that a run that says Encrypted and gets a new context in which nothing is hidden keeps the new
	 * context, with the first moment of the old kept value. The next step then reads the context its last step saved.
	 */
	@IsTest
	private static void reKeepsAChangedRunContext()
	{
		Datetime firstMoment = Datetime.now().addDays(-DAYS_SINCE_THE_FIRST_MOMENT);
		AsyncChainExecution__c run = newRun(CONTEXT_OF_THE_FIRST_STEP);
		makeKeptCopy(run, CONTEXT_WITH_A_CARD, firstMoment);
		saveRecord(run);

		run.ContextData__c = CONTEXT_OF_THE_SECOND_STEP;
		SVC_EncryptedValue.OpeningResult result = assertKept(saveAndReadBack(run), CONTEXT_OF_THE_SECOND_STEP, 'a run with a changed context');

		Assert.areEqual(firstMoment, result.keptValue.firstMoment, 'Expected the first moment of the old kept value');
	}

	/**
	 * @description Tests that a run that says Encrypted and is saved with a blank context keeps its old encrypted
	 * context, and that the next read refuses it, because the kept value no longer belongs to the text in the field.
	 */
	@IsTest
	private static void keepsTheOldContextWhenARunIsSavedBlank()
	{
		AsyncChainExecution__c run = newRun(CONTEXT_OF_THE_FIRST_STEP);
		makeKeptCopy(run, CONTEXT_WITH_A_CARD, Datetime.now());
		SObject kept = saveAndReadBack(run);

		run.ContextData__c = null;
		SObject stored = saveAndReadBack(run);

		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED, stored.get(AsyncChainExecution__c.ReusableDataProtection__c),
				'Expected the run saved with a blank context to still say Encrypted');
		Assert.areEqual(kept.get(AsyncChainExecution__c.HiddenContextData__c), stored.get(AsyncChainExecution__c.HiddenContextData__c),
				'Expected the run to keep its old encrypted context');
		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.UNREADABLE, SVC_EncryptedValue.openKeptValue((String)stored.get(AsyncChainExecution__c.HiddenContextData__c),
				stored, AsyncChainExecution__c.ContextData__c, SVC_EncryptedValue.readKey()).outcome, 'Expected the next read to refuse the old encrypted context');
	}

	/**
	 * @description Tests that a run that says Encrypted, whose old kept value fails its check against tampering, is only
	 * masked when it is saved with a new context in which nothing is hidden, and the save does not fail. Without a first
	 * moment it can trust, the period would start again, so nothing is kept.
	 */
	@IsTest
	private static void masksARunWhoseOldContextCannotBeOpened()
	{
		AsyncChainExecution__c run = newRun(CONTEXT_OF_THE_FIRST_STEP);
		makeKeptCopy(run, CONTEXT_WITH_A_CARD, Datetime.now());
		run.HiddenContextData__c = changeOneCharacter(run.HiddenContextData__c, ENCRYPTED_DATA_PART);
		saveRecord(run);

		run.ContextData__c = CONTEXT_OF_THE_SECOND_STEP;

		assertOnlyMasked(saveAndReadBack(run), 'a run whose old kept context was changed');
	}

	/**
	 * @description Tests that a call whose old kept value fails its check against tampering is only masked when a rule
	 * hides a new value in it, and the save does not fail. Without a first moment it can trust, the period would start
	 * again, so nothing is kept.
	 */
	@IsTest
	private static void masksWhenTheOldEncryptedTextCannotBeOpened()
	{
		registerCardRule(ApiCall__c.RequestParameters__c);
		ApiCall__c call = newOutboundCall(MASKED_REQUEST_PARAMETERS);
		makeKeptCopy(call, REQUEST_PARAMETERS, Datetime.now());
		call.HiddenRequestParameters__c = changeOneCharacter(call.HiddenRequestParameters__c, ENCRYPTED_DATA_PART);
		saveRecord(call);

		call.RequestParameters__c = CHANGED_REQUEST_PARAMETERS;

		assertOnlyMasked(saveAndReadBack(call), 'a call whose old kept value was changed');
	}

	/**
	 * @description Tests that editing the masked parameters of a kept call, with nothing new to hide, changes nothing
	 * at the save: the call still says Encrypted and keeps its encrypted text. The kept value no longer belongs to the
	 * text in the field, so it does not open, and the framework never sends a request the record no longer shows.
	 */
	@IsTest
	private static void leavesAnEditedMaskAsItIs()
	{
		registerCardRule(ApiCall__c.RequestParameters__c);
		ApiCall__c call = newOutboundCall(REQUEST_PARAMETERS);
		SObject kept = saveAndReadBack(call);

		call.RequestParameters__c = EDITED_MASKED_REQUEST_PARAMETERS;
		SObject edited = saveAndReadBack(call);

		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED, edited.get(ApiCall__c.ReusableDataProtection__c), 'Expected the call to still say Encrypted');
		Assert.areEqual(kept.get(ApiCall__c.HiddenRequestParameters__c), edited.get(ApiCall__c.HiddenRequestParameters__c),
				'Expected the encrypted text to be left as it was');
		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.UNREADABLE, SVC_EncryptedValue.openKeptValue((String)edited.get(ApiCall__c.HiddenRequestParameters__c),
				edited, ApiCall__c.RequestParameters__c, SVC_EncryptedValue.readKey()).outcome, 'Expected the kept value not to open for the edited mask');
	}

	/**
	 * @description Tests that a kept call saved Completed, Failed or Aborted has its encrypted field emptied and says
	 * Masked. A failed call's issue carries its own kept value for a Retry.
	 */
	@IsTest
	private static void emptiesWhenACallEnds()
	{
		registerCardRule(ApiCall__c.RequestParameters__c);
		for(String endStatus : new List<String> {SEL_ApiCall.STATUS_COMPLETED, SEL_ApiCall.STATUS_FAILED, SEL_ApiCall.STATUS_ABORTED})
		{
			ApiCall__c call = newOutboundCall(REQUEST_PARAMETERS);
			SObject kept = saveAndReadBack(call);
			assertKept(kept, REQUEST_PARAMETERS, 'a call before it is saved ' + endStatus);

			call.RequestParameters__c = (String)kept.get(ApiCall__c.RequestParameters__c);
			call.Status__c = endStatus;

			assertOnlyMasked(saveAndReadBack(call), 'a call saved ' + endStatus);
		}
	}

	/**
	 * @description Tests that a kept issue saved Resolved has its encrypted field emptied and says Masked.
	 */
	@IsTest
	private static void emptiesWhenAnIssueIsResolved()
	{
		registerCardRule(ApiIssue__c.RequestParameters__c);
		ApiIssue__c issue = newOutboundIssue(REQUEST_PARAMETERS);
		SObject kept = saveAndReadBack(issue);
		assertKept(kept, REQUEST_PARAMETERS, 'an open issue');

		issue.RequestParameters__c = (String)kept.get(ApiIssue__c.RequestParameters__c);
		issue.Status__c = SEL_ApiIssue.STATUS_RESOLVED;

		assertOnlyMasked(saveAndReadBack(issue), 'an issue saved Resolved');
	}

	/**
	 * @description Tests that a kept run saved Completed or Aborted has its encrypted field emptied and says Masked, and
	 * that a run saved Failed or Stalled keeps its value, because an operator's Retry needs it. The runs are saved with
	 * their status as new records, as a copy of a run is.
	 */
	@IsTest
	private static void emptiesWhenARunEnds()
	{
		for(String endStatus : new List<String> {SEL_AsyncChainExecution.STATUS_COMPLETED, SEL_AsyncChainExecution.STATUS_ABORTED})
		{
			AsyncChainExecution__c run = newRunInStatus(endStatus);
			makeKeptCopy(run, CONTEXT_WITH_A_CARD, Datetime.now());

			assertOnlyMasked(saveAndReadBack(run), 'a run saved ' + endStatus);
		}
		for(String waitingStatus : new List<String> {SEL_AsyncChainExecution.STATUS_FAILED, SEL_AsyncChainExecution.STATUS_STALLED})
		{
			AsyncChainExecution__c run = newRunInStatus(waitingStatus);
			makeKeptCopy(run, CONTEXT_WITH_A_CARD, Datetime.now());

			assertKept(saveAndReadBack(run), CONTEXT_WITH_A_CARD, 'a run saved ' + waitingStatus);
		}
	}

	/**
	 * @description Tests that a record that does not say Encrypted is saved with an empty encrypted field, whatever it
	 * arrived with: a clean call and a Masked call that both carry an encrypted text.
	 */
	@IsTest
	private static void emptiesARecordThatIsNotEncrypted()
	{
		ApiCall__c cleanCall = newOutboundCall(MASKED_REQUEST_PARAMETERS);
		makeKeptCopy(cleanCall, REQUEST_PARAMETERS, Datetime.now());
		cleanCall.ReusableDataProtection__c = null;
		ApiCall__c maskedCall = newOutboundCall(MASKED_REQUEST_PARAMETERS);
		makeKeptCopy(maskedCall, REQUEST_PARAMETERS, Datetime.now());
		maskedCall.ReusableDataProtection__c = UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED;

		SObject storedClean = saveAndReadBack(cleanCall);
		SObject storedMasked = saveAndReadBack(maskedCall);

		Assert.isNull(storedClean.get(ApiCall__c.ReusableDataProtection__c), 'Expected the clean call to stay blank');
		Assert.isNull(storedClean.get(ApiCall__c.HiddenRequestParameters__c), 'Expected the clean call\'s encrypted field to be emptied');
		assertOnlyMasked(storedMasked, 'a Masked call that carried an encrypted text');
	}

	/**
	 * @description Tests that one save of 200 new calls that each hide a value keeps every value, in an org whose key an
	 * earlier save made. The key is read once for the save, so the save makes far fewer queries than it has calls. The
	 * limits the save used are in the debug log of the test, under the limits of the test's own block.
	 */
	@IsTest
	private static void keepsTheValuesOfTwoHundredCallsInOneSave()
	{
		insertOrganizationKeyRow(EncodingUtil.base64Encode(UTIL_Crypto.generateEncryptionKey()));
		registerCardRule(ApiCall__c.RequestParameters__c);
		List<ApiCall__c> calls = newOutboundCalls(CALLS_IN_ONE_SAVE);

		Test.startTest();
		insertRecords(calls);
		Integer queries = UTIL_Limits.soqlQueries().used();
		Test.stopTest();

		assertKept(readStored(calls[0]), REQUEST_PARAMETERS, 'the first call of the save');
		assertKept(readStored(calls[CALLS_IN_ONE_SAVE - 1]), REQUEST_PARAMETERS, 'the last call of the save');
		Assert.isTrue(queries < CALLS_IN_ONE_SAVE / QUERY_SHARE_OF_THE_CALLS, 'Expected the save to make fewer than '
				+ CALLS_IN_ONE_SAVE / QUERY_SHARE_OF_THE_CALLS + ' queries, it made ' + queries);
	}

	/**
	 * @description Tests that one save of 200 new calls that each hide a value keeps every value when the org has no key
	 * yet, so the save makes it. A key made in this transaction is never held in memory past the save event, but it is
	 * read once for the event, so the save does not make one query for each call.
	 */
	@IsTest
	private static void keepsTheValuesOfTwoHundredCallsInTheSaveThatMakesTheKey()
	{
		registerCardRule(ApiCall__c.RequestParameters__c);
		List<ApiCall__c> calls = newOutboundCalls(CALLS_IN_ONE_SAVE);

		Test.startTest();
		insertRecords(calls);
		Integer queries = UTIL_Limits.soqlQueries().used();
		Test.stopTest();

		assertKept(readStored(calls[0]), REQUEST_PARAMETERS, 'the first call of the save');
		assertKept(readStored(calls[CALLS_IN_ONE_SAVE - 1]), REQUEST_PARAMETERS, 'the last call of the save');
		Assert.isTrue(queries < CALLS_IN_ONE_SAVE / QUERY_SHARE_OF_THE_CALLS, 'Expected the save that makes the key to make fewer than '
				+ CALLS_IN_ONE_SAVE / QUERY_SHARE_OF_THE_CALLS + ' queries, it made ' + queries);
	}

	/**
	 * @description Tests that keeping a value holds its real text in memory once: from before the hand-over to after
	 * it, the heap grows by the encrypted text the record now holds, and by no second copy of the real text. The real
	 * text is the largest that fits the encrypted field.
	 */
	@IsTest
	private static void keepsTheRealTextOnlyOnce()
	{
		Blob key = SVC_EncryptedValue.readOrCreateKey();
		ApiCall__c call = newOutboundCall(MASKED_REQUEST_PARAMETERS);
		String realText = FILL_CHARACTER.repeat(findLargestFittingRealTextLength(call, key));

		Integer heapBefore = UTIL_Limits.heapSize().used();
		SVC_EncryptedValue.keepHiddenValue(call, ApiCall__c.RequestParameters__c, realText, null);
		Integer heapAfterKeeping = UTIL_Limits.heapSize().used();
		Integer encryptedLength = call.HiddenRequestParameters__c?.length();
		call.HiddenRequestParameters__c = null;
		Integer heldBesideTheEncryptedText = UTIL_Limits.heapSize().used() - heapBefore;

		Assert.isNotNull(encryptedLength, 'Expected the largest real text that fits to be kept');
		Assert.isTrue(heldBesideTheEncryptedText < realText.length() / REAL_TEXT_SHARE_ALLOWED_BESIDE_THE_ENCRYPTED_TEXT,
				'Expected no second copy of the real text to be held: the heap grew by ' + (heapAfterKeeping - heapBefore) + ' bytes while keeping, and '
				+ heldBesideTheEncryptedText + ' bytes stayed held beside the encrypted text of ' + encryptedLength + ' characters');
	}

	/**
	 * @description Tests that a call that says Encrypted, whose encrypted field was read and is empty, is refused as no
	 * longer usable. The field was read, so the reading method does not read it again by Id: the refusal makes no query.
	 */
	@IsTest
	private static void refusesEncryptedWithAnEmptyField()
	{
		ApiCall__c call = newOutboundCall(MASKED_REQUEST_PARAMETERS);
		call.ReusableDataProtection__c = UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED;
		SObject stored = saveAndReadBack(call);
		Integer queriesBefore = UTIL_Limits.soqlQueries().used();

		assertRefusedAsNoLongerUsable(stored, 'a call whose encrypted field is empty');

		Integer queries = UTIL_Limits.soqlQueries().used() - queriesBefore;
		Assert.isNull(stored.get(ApiCall__c.HiddenRequestParameters__c), 'Expected the encrypted field of the stored call to be empty');
		Assert.areEqual(0, queries, 'Expected the refusal to make no query, it made ' + queries);
	}

	/**
	 * @description Tests that a kept value is refused as no longer usable when masking is switched off for API calls,
	 * the object the real text would be put into. This holds for a call, and for an issue even while masking is on for
	 * issues, because a Retry of an issue puts its text into a new call. A run, whose text goes into a run, still reads
	 * its kept value.
	 *
	 * Each refusal logs a warning that says masking is off.
	 */
	@IsTest
	private static void refusesWhenMaskingIsOffForTheCallObject()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		registerMaskingSettings(new Map<SObjectType, Boolean>
		{
				ApiCall__c.SObjectType => false,
				ApiIssue__c.SObjectType => true,
				AsyncChainExecution__c.SObjectType => true
		});
		ApiCall__c call = newOutboundCall(MASKED_REQUEST_PARAMETERS);
		makeKeptCopy(call, REQUEST_PARAMETERS, Datetime.now());
		ApiIssue__c issue = newOutboundIssue(MASKED_REQUEST_PARAMETERS);
		makeKeptCopy(issue, REQUEST_PARAMETERS, Datetime.now());
		AsyncChainExecution__c run = newRun(CONTEXT_OF_THE_FIRST_STEP);
		makeKeptCopy(run, CONTEXT_WITH_A_CARD, Datetime.now());

		Test.startTest();
		assertRefusedAsNoLongerUsable(call, 'a call, with masking off for API calls');
		assertRefusedAsNoLongerUsable(issue, 'an issue, with masking off for API calls');
		assertReadsTheRealText(run, CONTEXT_WITH_A_CARD, 'a run, with masking on for chain runs');
		Test.stopTest();

		List<LogEntry__c> refusals = findRefusalWarnings();
		Assert.areEqual(TWO_REFUSALS, refusals.size(), 'Expected one warning for the call and one for the issue, got ' + refusals.size());
		for(LogEntry__c refusal : refusals)
		{
			Assert.isTrue(refusal.Message__c.contains(SVC_EncryptedValue.REFUSAL_MASKING_OFF), 'Expected the warning to say masking is off, got: ' + refusal.Message__c);
		}
	}

	/**
	 * @description Tests that the kept context of a run is refused as no longer usable when masking is switched off for
	 * chain runs, the object its real text is put back into. A call, whose text goes into a call, still reads its kept
	 * value.
	 */
	@IsTest
	private static void refusesWhenMaskingIsOffForTheRunObject()
	{
		registerMaskingSettings(new Map<SObjectType, Boolean>
		{
				ApiCall__c.SObjectType => true,
				ApiIssue__c.SObjectType => true,
				AsyncChainExecution__c.SObjectType => false
		});
		ApiCall__c call = newOutboundCall(MASKED_REQUEST_PARAMETERS);
		makeKeptCopy(call, REQUEST_PARAMETERS, Datetime.now());
		AsyncChainExecution__c run = newRun(CONTEXT_OF_THE_FIRST_STEP);
		makeKeptCopy(run, CONTEXT_WITH_A_CARD, Datetime.now());

		assertRefusedAsNoLongerUsable(run, 'a run, with masking off for chain runs');
		assertReadsTheRealText(call, REQUEST_PARAMETERS, 'a call, with masking on for API calls');
	}

	/**
	 * @description Tests that a kept value is refused as no longer usable when the masking framework is switched off for
	 * the whole org by its feature flag, even though the trigger settings still ask for masking.
	 */
	@IsTest
	private static void refusesWhenMaskingIsSwitchedOff()
	{
		TST_Factory.newDisabledFeatureFlag(UTIL_FrameworkMasker.FLAG_MASKING_FRAMEWORK_ENABLED);
		ApiCall__c call = newOutboundCall(MASKED_REQUEST_PARAMETERS);
		makeKeptCopy(call, REQUEST_PARAMETERS, Datetime.now());

		assertRefusedAsNoLongerUsable(call, 'a call, with the masking framework switched off');
	}

	/**
	 * @description Tests that a value kept before the switch FLAG_KEEP_HIDDEN_VALUES_FOR_REUSE was turned off is still
	 * read. The switch only stops new values from being kept.
	 */
	@IsTest
	private static void readsAKeptValueWithTheSwitchOff()
	{
		TST_Factory.newFeatureFlag(UTIL_FrameworkMasker.FLAG_MASKING_FRAMEWORK_ENABLED);
		TST_Factory.newDisabledFeatureFlag(SVC_EncryptedValue.FLAG_KEEP_HIDDEN_VALUES_FOR_REUSE);
		ApiCall__c call = newOutboundCall(MASKED_REQUEST_PARAMETERS);
		makeKeptCopy(call, REQUEST_PARAMETERS, Datetime.now());

		assertReadsTheRealText(call, REQUEST_PARAMETERS, 'a call kept before the switch was turned off');
	}

	/**
	 * @description Tests that a kept value that cannot be opened is refused as no longer usable, with one warning that
	 * says why. Here the value was first kept one minute more than RETENTION_DAYS days ago. The other reasons the opening
	 * refuses a value (another owner, another triggering record, a changed mask, a changed text, a missing key) are
	 * tested on openKeptValue itself, and give the same refusal here.
	 */
	@IsTest
	private static void turnsARefusedOpenIntoNoLongerUsable()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		TST_Factory.newFeatureFlag(UTIL_FrameworkMasker.FLAG_MASKING_FRAMEWORK_ENABLED);
		ApiCall__c call = newOutboundCall(MASKED_REQUEST_PARAMETERS);
		saveRecord(call);
		makeKeptCopy(call, REQUEST_PARAMETERS, Datetime.now().addDays(-SVC_EncryptedValue.RETENTION_DAYS).addMinutes(-ONE_MINUTE));

		Test.startTest();
		assertRefusedAsNoLongerUsable(call, 'a call whose value was kept longer ago than its days allow');
		Test.stopTest();

		List<LogEntry__c> refusals = findRefusalWarnings();
		Assert.isNotNull(call.Id, 'Expected the call to be saved, so the warning names its Id');
		Assert.areEqual(1, refusals.size(), 'Expected one warning about the refusal, got ' + refusals.size());
		Assert.areEqual(String.format(SVC_EncryptedValue.WARNING_KEPT_VALUE_REFUSED, new List<Object> {call.Id, SVC_EncryptedValue.REFUSAL_PERIOD_ENDED}),
				refusals[0].Message__c, 'Expected the warning to say the days the value can be used for have passed');
	}

	/**
	 * @description Tests that a kept value is refused as no longer usable when the org has no encryption key row. The
	 * call carries an encrypted text, made with a key that was never saved. The refusal logs one warning that names the
	 * call's Id and says the key is missing.
	 */
	@IsTest
	private static void refusesWhenTheKeyIsMissing()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		TST_Factory.newFeatureFlag(UTIL_FrameworkMasker.FLAG_MASKING_FRAMEWORK_ENABLED);
		ApiCall__c call = newOutboundCall(MASKED_REQUEST_PARAMETERS);
		saveRecord(call);
		call.HiddenRequestParameters__c = SVC_EncryptedValue.encryptKeptValue(
				new SVC_EncryptedValue.KeptValue(call, REQUEST_PARAMETERS, MASKED_REQUEST_PARAMETERS, Datetime.now()), UTIL_Crypto.generateEncryptionKey());
		call.ReusableDataProtection__c = UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED;

		Test.startTest();
		assertRefusedAsNoLongerUsable(call, 'a kept call, with no key row in the org');
		Test.stopTest();

		List<LogEntry__c> refusals = findRefusalWarnings();
		Assert.isNull(SVC_EncryptedValue.readKey(), 'Expected the org to have no key');
		Assert.areEqual(1, refusals.size(), 'Expected one warning about the refusal, got ' + refusals.size());
		Assert.areEqual(String.format(SVC_EncryptedValue.WARNING_KEPT_VALUE_REFUSED, new List<Object> {call.Id, SVC_EncryptedValue.REFUSAL_KEY_MISSING}),
				refusals[0].Message__c, 'Expected the warning to name the call and say the key is missing');
	}

	/**
	 * @description Tests that a field other than the working field of a run that says Encrypted is refused as masked,
	 * with no warning. Here the first context of the run holds the same mask as its context. Only the context has a kept
	 * value, so its real text must never be given back as the first context.
	 */
	@IsTest
	private static void refusesAnotherFieldOfAnEncryptedRun()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		TST_Factory.newFeatureFlag(UTIL_FrameworkMasker.FLAG_MASKING_FRAMEWORK_ENABLED);
		AsyncChainExecution__c run = newRun(CONTEXT_OF_THE_FIRST_STEP);
		run.InitialContextData__c = CONTEXT_OF_THE_FIRST_STEP;
		makeKeptCopy(run, CONTEXT_WITH_A_CARD, Datetime.now());

		Test.startTest();
		try
		{
			String text = UTIL_FrameworkMasker.readWorkingFieldValue(run, AsyncChainExecution__c.InitialContextData__c);
			Assert.fail('Expected the first context of a kept run to be refused, got a text of ' + text?.length() + ' characters');
		}
		catch(Exception error)
		{
			Assert.isInstanceOfType(error, UTIL_Exceptions.HiddenValueException.class, 'Expected a HiddenValueException, got ' + error.getTypeName());
			Assert.areEqual(UTIL_Exceptions.HiddenValueReason.MASKED, ((UTIL_Exceptions.HiddenValueException)error).reason,
					'Expected the first context to be refused as masked');
			Assert.areEqual(System.Label.HiddenValue_Reason, error.getMessage(), 'Expected the label that says a masking rule hid the value');
		}
		Test.stopTest();

		Assert.isTrue(findRefusalWarnings().isEmpty(), 'Expected no warning about a refused kept value');
	}

	/**
	 * @description Tests that a call, an issue and a run that say Encrypted but were read without their encrypted field
	 * have that field read by their Id, with one query each, and give back the real text. The Chain Monitor hands a run
	 * over this way.
	 */
	@IsTest
	private static void readsTheFieldByIdWhenTheRecordLacksIt()
	{
		insertOrganizationKeyRow(EncodingUtil.base64Encode(UTIL_Crypto.generateEncryptionKey()));
		registerCardRule(ApiCall__c.RequestParameters__c);
		registerCardRule(ApiIssue__c.RequestParameters__c);
		registerCardRule(AsyncChainExecution__c.ContextData__c);
		List<String> realTexts = new List<String> {REQUEST_PARAMETERS, PARAMETERS_FOR_THE_CARD_RULE, CONTEXT_WITH_A_CARD};
		List<SObject> records = new List<SObject> {newOutboundCall(REQUEST_PARAMETERS), newOutboundIssue(PARAMETERS_FOR_THE_CARD_RULE), newRun(CONTEXT_WITH_A_CARD)};

		for(Integer index = 0; index < records.size(); index++)
		{
			SObject record = records[index];
			String realText = realTexts[index];
			saveRecord(record);
			SObject withoutTheField = readStoredWithoutTheEncryptedField(record);
			String what = 'a ' + record.getSObjectType() + ' read without its encrypted field';
			Integer queriesBefore = UTIL_Limits.soqlQueries().used();

			assertReadsTheRealText(withoutTheField, realText, what);

			Integer queries = UTIL_Limits.soqlQueries().used() - queriesBefore;
			Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED, withoutTheField.get(PROTECTION_FIELD_BY_OBJECT.get(record.getSObjectType())),
					'Expected ' + what + ' to say Encrypted');
			Assert.isFalse(withoutTheField.isSet(ENCRYPTED_FIELD_BY_OBJECT.get(record.getSObjectType())), 'Expected ' + what + ' to lack the field');
			Assert.areEqual(ONE_QUERY, queries, 'Expected one query to read the field of ' + what + ', got ' + queries);
		}
	}

	/**
	 * @description Tests that a kept call built in memory, with no Id, is sent with its real parameters. The step that
	 * looks up the status of calls handed in leaves a call with no Id as it is, and the reading method opens the
	 * encrypted text the call carries.
	 */
	@IsTest
	private static void readsACallBuiltInMemory()
	{
		registerTheSendingService();
		ApiCall__c call = newCallOfTheSendingService(CARD_REPLACEMENT);
		makeKeptCopy(call, REAL_PARAMETERS_OF_A_SENT_CALL, Datetime.now());
		Id idBeforeTheSend = call.Id;

		Test.startTest();
		API_Base handler = API_Dispatcher.execute(call);
		Test.stopTest();

		Assert.isNull(idBeforeTheSend, 'Expected the call to be built in memory, with no Id');
		Assert.areEqual(SEL_ApiCall.STATUS_COMPLETED, handler.apiCall.Status__c, 'Expected the call to be sent from its real parameters, got the error: '
				+ handler.apiCall.ErrorMessages__c);
		Assert.areEqual(CARD_NUMBER, parameterValueRead, 'Expected the handler to read the real card number');
	}

	/**
	 * @description Tests that kept calls handed to the dispatcher without their encrypted field get it in one query for
	 * the whole list, and are each sent from their real parameters. Without that query, each call would be read by its
	 * Id, one query for each call, and the dispatcher would make more queries than the test allows.
	 */
	@IsTest
	private static void loadsTheEncryptedFieldForAListInOneQuery()
	{
		insertOrganizationKeyRow(EncodingUtil.base64Encode(UTIL_Crypto.generateEncryptionKey()));
		registerCardRule(ApiCall__c.RequestParameters__c);
		registerTheSendingService();
		List<ApiCall__c> keptCalls = new List<ApiCall__c>();
		for(Integer index = 0; index < CALLS_IN_ONE_DISPATCH; index++)
		{
			keptCalls.add(newCallOfTheSendingService(CARD_NUMBER));
		}
		insertRecords(keptCalls);
		Set<Id> callIds = new Map<Id, ApiCall__c>(keptCalls).keySet();
		List<ApiCall__c> calls = new SEL_ApiCall().findById(callIds);
		Integer queries;

		Test.startTest();
		Integer queriesBefore = UTIL_Limits.soqlQueries().used();
		List<API_Base> handlers = API_Dispatcher.execute(calls);
		queries = UTIL_Limits.soqlQueries().used() - queriesBefore;
		Test.stopTest();

		Assert.areEqual(CALLS_IN_ONE_DISPATCH, handlers.size(), 'Expected every call to be handled');
		for(API_Base handler : handlers)
		{
			Assert.areEqual(SEL_ApiCall.STATUS_COMPLETED, handler.apiCall.Status__c, 'Expected each call to be sent from its real parameters, got the error: '
					+ handler.apiCall.ErrorMessages__c);
		}
		Assert.areEqual(CARD_NUMBER, parameterValueRead, 'Expected the handler to read the real card number');
		Assert.isTrue(queries < CALLS_IN_ONE_DISPATCH / QUERY_SHARE_OF_THE_CALLS, 'Expected the dispatcher to make fewer than '
				+ CALLS_IN_ONE_DISPATCH / QUERY_SHARE_OF_THE_CALLS + ' queries for ' + CALLS_IN_ONE_DISPATCH + ' calls, it made ' + queries);
	}

	/**
	 * @description Tests that the list step loads the encrypted field with one query for the whole list, onto the calls
	 * that say Encrypted, have an Id and lack the field.
	 */
	@IsTest
	private static void loadsTheEncryptedFieldOntoEachCallOfTheList()
	{
		insertOrganizationKeyRow(EncodingUtil.base64Encode(UTIL_Crypto.generateEncryptionKey()));
		registerCardRule(ApiCall__c.RequestParameters__c);
		List<ApiCall__c> keptCalls = newOutboundCalls(CALLS_IN_ONE_JOB);
		insertRecords(keptCalls);
		List<ApiCall__c> calls = new SEL_ApiCall().findRequestById(new Map<Id, ApiCall__c>(keptCalls).keySet());

		Integer queriesBefore = UTIL_Limits.soqlQueries().used();
		UTIL_FrameworkMasker.loadReusableDataProtection(calls);
		Integer queries = UTIL_Limits.soqlQueries().used() - queriesBefore;

		Assert.areEqual(ONE_QUERY, queries, 'Expected one query to load the encrypted field of ' + CALLS_IN_ONE_JOB + ' calls, got ' + queries);
		for(ApiCall__c call : calls)
		{
			Assert.isTrue(String.isNotBlank(call.HiddenRequestParameters__c), 'Expected the encrypted field to be loaded onto call ' + call.Id);
		}
	}

	/**
	 * @description Tests that the copy of a kept call's three fields onto an issue takes them as they are: the mask, the
	 * value Encrypted and the same encrypted text, which still opens on the issue to the call's real text. A call read
	 * without its encrypted field gives the issue an empty encrypted field.
	 */
	@IsTest
	private static void copiesTheThreeFieldsAsTheyAre()
	{
		registerCardRule(ApiCall__c.RequestParameters__c);
		ApiCall__c keptCall = newOutboundCall(REQUEST_PARAMETERS);
		ApiCall__c storedCall = (ApiCall__c)saveAndReadBack(keptCall);
		ApiIssue__c issue = newOutboundIssue(null);
		ApiIssue__c issueOfACallReadWithoutTheField = newOutboundIssue(null);

		SVC_EncryptedValue.copyHiddenValueFields(storedCall, issue);
		SVC_EncryptedValue.copyHiddenValueFields(readStoredWithoutTheEncryptedField(keptCall), issueOfACallReadWithoutTheField);

		Assert.areEqual(storedCall.RequestParameters__c, issue.RequestParameters__c, 'Expected the issue to get the mask of the call');
		Assert.areEqual(storedCall.ReusableDataProtection__c, issue.ReusableDataProtection__c, 'Expected the issue to get the value Encrypted of the call');
		assertSameBytes(storedCall.HiddenRequestParameters__c, issue.HiddenRequestParameters__c, 'the encrypted text copied onto the issue');
		assertReadsTheRealText(issue, REQUEST_PARAMETERS, 'the issue the kept value was copied onto');
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED, issueOfACallReadWithoutTheField.ReusableDataProtection__c,
				'Expected the issue of a call read without the field to say Encrypted');
		Assert.isNull(issueOfACallReadWithoutTheField.HiddenRequestParameters__c, 'Expected the issue of a call read without the field to get an empty one');
	}

	/**
	 * @description Tests that the warning of a refusal names the record's Id and the reason, and holds no text of the
	 * record: not the real text, not the masked text and not the encrypted text. Here the mask in the call was edited
	 * after its value was kept, so the value does not belong to the call any more.
	 */
	@IsTest
	private static void logsTheReasonWithTheIdAndNoText()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		registerCardRule(ApiCall__c.RequestParameters__c);
		ApiCall__c call = newOutboundCall(REQUEST_PARAMETERS);
		SObject stored = saveAndReadBack(call);
		stored.put(ApiCall__c.RequestParameters__c, EDITED_MASKED_REQUEST_PARAMETERS);
		String encryptedText = (String)stored.get(ApiCall__c.HiddenRequestParameters__c);

		Test.startTest();
		assertRefusedAsNoLongerUsable(stored, 'a call whose mask was edited');
		Test.stopTest();

		List<LogEntry__c> refusals = findRefusalWarnings();
		Assert.areEqual(1, refusals.size(), 'Expected one warning about the refusal, got ' + refusals.size());
		String message = refusals[0].Message__c;
		Assert.areEqual(String.format(SVC_EncryptedValue.WARNING_KEPT_VALUE_REFUSED, new List<Object> {call.Id, SVC_EncryptedValue.REFUSAL_NOT_OF_THIS_RECORD}),
				message, 'Expected the warning to name the call and say the value does not belong to it');
		Assert.isFalse(message.contains(CARD_NUMBER), 'Expected the warning to hold no real text');
		Assert.isFalse(message.contains(EDITED_MASKED_REQUEST_PARAMETERS), 'Expected the warning to hold no masked text');
		Assert.isFalse(message.contains(encryptedText), 'Expected the warning to hold no encrypted text');
	}

	/**
	 * @description Finds, by halving the range each time, the largest length of a real text, made of one character
	 * repeated, whose encrypted text still fits the Hidden Request Parameters field of an API call. Each try encrypts
	 * the value and measures the result. The range starts at zero, which fits, and at the field's length, which never
	 * fits because the encrypted text is longer than the real text.
	 *
	 * @param call The API call the kept value is made for.
	 * @param key The key to encrypt with.
	 *
	 * @return The largest real text length whose encrypted text fits.
	 */
	private static Integer findLargestFittingRealTextLength(ApiCall__c call, Blob key)
	{
		Integer fieldLength = UTIL_SObjectDescribe.getCachedFieldDescribe(ApiCall__c.HiddenRequestParameters__c).getLength();
		Integer fitting = 0;
		Integer tooLong = fieldLength;
		while(tooLong - fitting > 1)
		{
			Integer middle = fitting + (tooLong - fitting) / 2;
			if(SVC_EncryptedValue.encryptKeptValue(newKeptValueOfLength(call, middle), key).length() > fieldLength)
			{
				tooLong = middle;
			}
			else
			{
				fitting = middle;
			}
		}
		return fitting;
	}

	/**
	 * @description Builds an API call in memory, with no Id.
	 *
	 * @param serviceName The service name of the call.
	 * @param triggeringRecordValue The triggering record value of the call; may be blank.
	 * @param maskedText The text in the call's Request Parameters field.
	 *
	 * @return The call.
	 */
	private static ApiCall__c newCall(String serviceName, String triggeringRecordValue, String maskedText)
	{
		return (ApiCall__c)TST_Builder.of(ApiCall__c.SObjectType).withoutInsertion()
				.withOverride(ApiCall__c.ServiceName__c, serviceName)
				.withOverride(ApiCall__c.TriggeringRecordId__c, triggeringRecordValue)
				.withOverride(ApiCall__c.RequestParameters__c, maskedText)
				.build();
	}

	/**
	 * @description Builds a kept value for a call, kept now, whose real text is one character repeated to the given
	 * length.
	 *
	 * @param call The API call the value is kept for.
	 * @param realTextLength The number of characters in the real text.
	 *
	 * @return The kept value.
	 */
	private static SVC_EncryptedValue.KeptValue newKeptValueOfLength(ApiCall__c call, Integer realTextLength)
	{
		return new SVC_EncryptedValue.KeptValue(call, FILL_CHARACTER.repeat(realTextLength), MASKED_TEXT, Datetime.now());
	}

	/**
	 * @description Keeps HARD_REAL_TEXT for one call, encrypts it, and opens it for another call or the same one, with
	 * the same key.
	 *
	 * @param keptFor The call the value is kept for. Its Request Parameters field holds the masked text.
	 * @param openedFor The call the value is opened for.
	 * @param firstMoment When the value was first kept.
	 * @param key The key the value is encrypted and opened with.
	 *
	 * @return The result of the opening.
	 */
	private static SVC_EncryptedValue.OpeningResult encryptAndOpen(ApiCall__c keptFor, ApiCall__c openedFor, Datetime firstMoment, Blob key)
	{
		SVC_EncryptedValue.KeptValue keptValue = new SVC_EncryptedValue.KeptValue(keptFor, HARD_REAL_TEXT, keptFor.RequestParameters__c, firstMoment);
		return SVC_EncryptedValue.openKeptValue(SVC_EncryptedValue.encryptKeptValue(keptValue, key), openedFor, ApiCall__c.RequestParameters__c, key);
	}

	/**
	 * @description Changes the first character of one part of an encrypted text to another Base64 character.
	 *
	 * @param encryptedText The encrypted text.
	 * @param partIndex The part to change: 0 for the initial value, 1 for the encrypted data, 2 for the check.
	 *
	 * @return The encrypted text with one character changed.
	 */
	private static String changeOneCharacter(String encryptedText, Integer partIndex)
	{
		List<String> parts = encryptedText.split(PART_SEPARATOR);
		String part = parts[partIndex];
		String replacement = part.startsWith(REPLACEMENT_CHARACTERS[0]) ? REPLACEMENT_CHARACTERS[1] : REPLACEMENT_CHARACTERS[0];
		parts[partIndex] = replacement + part.substring(1);
		return String.join(parts, PART_SEPARATOR);
	}

	/**
	 * @description Builds, by hand, the parts of a whole kept text for a call of this test's service and triggering
	 * record, in the shape SVC_EncryptedValue writes. A test changes one part and encrypts the result, to forge a kept
	 * text the class would never write.
	 *
	 * @return The parts of the kept text, by name.
	 */
	private static Map<String, Object> newRawKeptText()
	{
		return new Map<String, Object>
		{
				RAW_KEY_OWNER => SERVICE_NAME,
				RAW_KEY_TRIGGERING_RECORD => TRIGGERING_RECORD_VALUE,
				RAW_KEY_REAL_TEXT => HARD_REAL_TEXT,
				RAW_KEY_MASKED_TEXT_HASH => SVC_EncryptedValue.buildMaskedTextHash(MASKED_TEXT),
				RAW_KEY_FIRST_MOMENT => Datetime.now()
		};
	}

	/**
	 * @description Writes the parts of a kept text as JSON and encrypts it with the key.
	 *
	 * @param rawKeptText The parts of the kept text.
	 * @param key The key to encrypt with.
	 *
	 * @return The encrypted text.
	 */
	private static String forgeEncryptedText(Map<String, Object> rawKeptText, Blob key)
	{
		return UTIL_Crypto.encryptWithIntegrity(key, JSON.serialize(rawKeptText));
	}

	/**
	 * @description Encrypts a forged kept text and opens it for the call.
	 *
	 * @param rawKeptText The parts of the kept text.
	 * @param call The API call it is opened for.
	 * @param key The key to encrypt and open with.
	 *
	 * @return The result of the opening.
	 */
	private static SVC_EncryptedValue.OpeningResult openForged(Map<String, Object> rawKeptText, ApiCall__c call, Blob key)
	{
		return SVC_EncryptedValue.openKeptValue(forgeEncryptedText(rawKeptText, key), call, ApiCall__c.RequestParameters__c, key);
	}

	/**
	 * @description Checks that two texts hold the same bytes, which is stricter than an equality of text.
	 *
	 * @param expected The text that was kept.
	 * @param actual The text that was opened.
	 * @param what What the text is, for the message.
	 */
	private static void assertSameBytes(String expected, String actual, String what)
	{
		Assert.areEqual(EncodingUtil.convertToHex(Blob.valueOf(expected)), EncodingUtil.convertToHex(Blob.valueOf(actual ?? UTIL_String.EMPTY)),
				'Expected ' + what + ' to open byte for byte');
	}

	/**
	 * @description Returns the warnings that SVC_EncryptedValue logged.
	 *
	 * @return The log entries at the warning level, logged at the place SVC_EncryptedValue names.
	 */
	private static List<LogEntry__c> findWarnings()
	{
		List<LogEntry__c> warnings = new List<LogEntry__c>();
		for(LogEntry__c entry : new SEL_LogEntry().findAllByMethod(SVC_EncryptedValue.LOG_LOCATION))
		{
			if(entry.LogLevel__c == LoggingLevel.WARN.name())
			{
				warnings.add(entry);
			}
		}
		return warnings;
	}

	/**
	 * @description Returns the warnings that say a kept value was refused, leaving out the warnings about the key.
	 *
	 * @return The refusal warnings that SVC_EncryptedValue logged.
	 */
	private static List<LogEntry__c> findRefusalWarnings()
	{
		String refusalStart = SVC_EncryptedValue.WARNING_KEPT_VALUE_REFUSED.substringBefore('{');
		List<LogEntry__c> refusals = new List<LogEntry__c>();
		for(LogEntry__c warning : findWarnings())
		{
			if(warning.Message__c?.startsWith(refusalStart) == true)
			{
				refusals.add(warning);
			}
		}
		return refusals;
	}

	/**
	 * @description Checks that the method that reads a working field refuses the record with the reason NO_LONGER_USABLE
	 * and the label HiddenValue_NoLongerUsableReason as its message.
	 *
	 * @param record The API call, API issue or chain run to read.
	 * @param what What the record is, for the messages.
	 */
	private static void assertRefusedAsNoLongerUsable(SObject record, String what)
	{
		try
		{
			String text = UTIL_FrameworkMasker.readWorkingFieldValue(record, WORKING_FIELD_BY_OBJECT.get(record.getSObjectType()));
			Assert.fail('Expected ' + what + ' to be refused, got a text of ' + text?.length() + ' characters');
		}
		catch(Exception error)
		{
			Assert.isInstanceOfType(error, UTIL_Exceptions.HiddenValueException.class, 'Expected a HiddenValueException for ' + what + ', got ' + error.getTypeName());
			Assert.areEqual(UTIL_Exceptions.HiddenValueReason.NO_LONGER_USABLE, ((UTIL_Exceptions.HiddenValueException)error).reason,
					'Expected ' + what + ' to be refused as no longer usable');
			Assert.areEqual(System.Label.HiddenValue_NoLongerUsableReason, error.getMessage(), 'Expected the label that says the value can no longer be used');
		}
	}

	/**
	 * @description Checks that the method that reads a working field gives back the real text of a kept record, byte for
	 * byte.
	 *
	 * @param record The API call, API issue or chain run to read.
	 * @param realText The real text that was kept.
	 * @param what What the record is, for the messages.
	 */
	private static void assertReadsTheRealText(SObject record, String realText, String what)
	{
		assertSameBytes(realText, UTIL_FrameworkMasker.readWorkingFieldValue(record, WORKING_FIELD_BY_OBJECT.get(record.getSObjectType())), 'the kept value of ' + what);
	}

	/**
	 * @description Switches the masking framework on and makes the trigger settings say, for each object given, whether
	 * masking runs for it. These settings are held in memory only. The settings of those objects carry no trigger
	 * actions.
	 *
	 * They replace every trigger setting of the org in the test, so a setting for the log event is added too, with the
	 * action that saves each warning as a log entry.
	 *
	 * @param applyMaskingByObject For each object, true when masking runs for it.
	 */
	private static void registerMaskingSettings(Map<SObjectType, Boolean> applyMaskingByObject)
	{
		TST_Factory.newFeatureFlag(UTIL_FrameworkMasker.FLAG_MASKING_FRAMEWORK_ENABLED);
		TriggerSetting__mdt logSetting = TST_Factory.newTriggerSetting(UTIL_SObjectDescribe.getObjectNameFromType(LogEntryEvent__e.SObjectType));
		List<TriggerSetting__mdt> settings = new List<TriggerSetting__mdt>
		{
				TST_Factory.newTriggerSettingWithActions(logSetting, new List<TriggerAction__mdt>
				{
						TST_Factory.newTriggerActionForContext(TRG_PersistLogEntry.class.getName(), logSetting, TriggerOperation.AFTER_INSERT)
				})
		};
		for(SObjectType objectType : applyMaskingByObject.keySet())
		{
			TriggerSetting__mdt setting = TST_Factory.newTriggerSetting(UTIL_SObjectDescribe.getObjectNameFromType(objectType),
					new Map<SObjectField, Object> {TriggerSetting__mdt.ApplyMasking__c => applyMaskingByObject.get(objectType)});
			settings.add(TST_Factory.newTriggerSettingWithActions(setting, new List<TriggerAction__mdt>()));
		}
		TST_Mock.register(TriggerSetting__mdt.SObjectType, settings);
	}

	/**
	 * @description Registers the setting and a mocked answer of the handler the dispatcher tests send through
	 * (KeptValueTestOutbound).
	 */
	private static void registerTheSendingService()
	{
		String serviceName = KeptValueTestOutbound.class.getName();
		TST_Factory.newOutboundApiSetting(serviceName, null);
		API_MockFactory.forService(serviceName).body(EMPTY_RESPONSE_BODY).statusCode(API_Base.HTTP_OK).register();
	}

	/**
	 * @description Builds an outbound call in memory for the handler KeptValueTestOutbound, with one parameter.
	 *
	 * @param parameterValue The value of the parameter PARAMETER_NAME.
	 *
	 * @return The call.
	 */
	private static ApiCall__c newCallOfTheSendingService(String parameterValue)
	{
		return TST_Factory.newOutboundApiCall(KeptValueTestOutbound.class.getName(), UserInfo.getUserId(), new Map<String, String> {PARAMETER_NAME => parameterValue});
	}

	/**
	 * @description Reads the stored row of a saved record with the fields these tests check, except its encrypted field,
	 * as a selector that leaves that field out reads it.
	 *
	 * @param record The saved record.
	 *
	 * @return The stored row, without its encrypted field.
	 */
	private static SObject readStoredWithoutTheEncryptedField(SObject record)
	{
		SObjectType objectType = record.getSObjectType();
		List<SObjectField> fields = new List<SObjectField>(STORED_FIELDS_BY_OBJECT.get(objectType));
		fields.remove(fields.indexOf(ENCRYPTED_FIELD_BY_OBJECT.get(objectType)));
		return new StoredRecordSelector(objectType, fields).findById(record.Id);
	}

	/**
	 * @description Saves the org-level key row with the given text, as a save made before the test would have left it.
	 *
	 * @param encodedKey The text to save in the row.
	 */
	private static void insertOrganizationKeyRow(String encodedKey)
	{
		TST_Builder.of(EncryptionKey__c.SObjectType)
				.withOverride(EncryptionKey__c.SetupOwnerId, UserInfo.getOrganizationId())
				.withOverride(EncryptionKey__c.EncodedKey__c, encodedKey)
				.build();
	}

	/**
	 * @description Switches masking on, switches on the setting that keeps a hidden value encrypted, and registers an
	 * active masking rule on one field, held in memory only.
	 *
	 * The masker reads only the registered rules in the running test, and the two switches do not depend on the org's
	 * own feature flag records. A test that needs keeping off turns it off after this call.
	 *
	 * @param field The field the rule masks.
	 * @param developerName The name of the rule.
	 * @param mode How the rule finds what it hides: a pattern anywhere in the text, or the value under a JSON key.
	 * @param pattern The pattern, or the name of the JSON key.
	 */
	private static void registerRule(SObjectField field, String developerName, String mode, String pattern)
	{
		TST_Factory.newFeatureFlag(UTIL_FrameworkMasker.FLAG_MASKING_FRAMEWORK_ENABLED);
		TST_Factory.newFeatureFlag(SVC_EncryptedValue.FLAG_KEEP_HIDDEN_VALUES_FOR_REUSE);
		MaskingRule__mdt rule = (MaskingRule__mdt)TST_Builder.of(MaskingRule__mdt.SObjectType).withOverrides(new Map<SObjectField, Object>
		{
				MaskingRule__mdt.DeveloperName => developerName,
				MaskingRule__mdt.Mode__c => mode,
				MaskingRule__mdt.Pattern__c => pattern,
				MaskingRule__mdt.Replacement__c => CARD_REPLACEMENT,
				MaskingRule__mdt.IsActive__c => true
		}).withoutInsertion(true).build();
		String objectName = UTIL_SObjectDescribe.getObjectNameFromType(UTIL_SObjectDescribe.getCachedFieldDescribe(field).getSObjectType());
		TST_Mock.of(MaskingTarget__mdt.SObjectType)
				.withOverride(MaskingTarget__mdt.IsActive__c, true)
				.withOverride(MaskingTarget__mdt.SObjectType__c, objectName)
				.withOverride(MaskingTarget__mdt.Field__c, objectName + UTIL_String.DOT + UTIL_SObjectDescribe.getCachedFieldName(field))
				.withOverride(MaskingTarget__mdt.Rule__c, rule)
				.build();
	}

	/**
	 * @description Switches masking on and registers the test card rule on one field.
	 *
	 * @param field The field the rule masks.
	 */
	private static void registerCardRule(SObjectField field)
	{
		registerRule(field, CARD_RULE_NAME, SEL_MaskingRule.MODE_REGEX, CARD_PATTERN);
	}

	/**
	 * @description Builds an outbound API call in memory, waiting for its send: it has this test's service and
	 * triggering record, and the status Processing, which neither ends the call nor starts a send when it is saved.
	 *
	 * @param requestParameters The call's request parameters.
	 *
	 * @return The call.
	 */
	private static ApiCall__c newOutboundCall(String requestParameters)
	{
		return (ApiCall__c)TST_Builder.of(ApiCall__c.SObjectType).withoutInsertion()
				.withOverride(ApiCall__c.ServiceName__c, SERVICE_NAME)
				.withOverride(ApiCall__c.TriggeringRecordId__c, TRIGGERING_RECORD_VALUE)
				.withOverride(ApiCall__c.Direction__c, SEL_ApiCall.TYPE_OUTBOUND)
				.withOverride(ApiCall__c.Status__c, SEL_ApiCall.STATUS_PROCESSING)
				.withOverride(ApiCall__c.RequestParameters__c, requestParameters)
				.build();
	}

	/**
	 * @description Builds an open outbound API issue in memory, with this test's service and triggering record.
	 *
	 * @param requestParameters The issue's request parameters.
	 *
	 * @return The issue.
	 */
	private static ApiIssue__c newOutboundIssue(String requestParameters)
	{
		return (ApiIssue__c)TST_Builder.of(ApiIssue__c.SObjectType).withoutInsertion()
				.withOverride(ApiIssue__c.ServiceName__c, SERVICE_NAME)
				.withOverride(ApiIssue__c.TriggeringRecordId__c, TRIGGERING_RECORD_VALUE)
				.withOverride(ApiIssue__c.Direction__c, SEL_ApiIssue.DIRECTION_OUTBOUND)
				.withOverride(ApiIssue__c.Status__c, SEL_ApiIssue.STATUS_OPEN)
				.withOverride(ApiIssue__c.RequestParameters__c, requestParameters)
				.build();
	}

	/**
	 * @description Builds a running chain run in memory, with this test's chain name.
	 *
	 * @param context The run's context.
	 *
	 * @return The run.
	 */
	private static AsyncChainExecution__c newRun(String context)
	{
		return (AsyncChainExecution__c)TST_Builder.of(AsyncChainExecution__c.SObjectType).withoutInsertion()
				.withOverride(AsyncChainExecution__c.ChainName__c, CHAIN_NAME)
				.withOverride(AsyncChainExecution__c.Status__c, SEL_AsyncChainExecution.STATUS_RUNNING)
				.withOverride(AsyncChainExecution__c.ContextData__c, context)
				.build();
	}

	/**
	 * @description Builds a chain run in memory with CONTEXT_OF_THE_FIRST_STEP, in the given status, with the fields that
	 * status needs on a new row: an end time and no active deduplication key for a run that ended, and a failure category
	 * for a Failed or Aborted run.
	 *
	 * @param status The status of the run.
	 *
	 * @return The run.
	 */
	private static AsyncChainExecution__c newRunInStatus(String status)
	{
		AsyncChainExecution__c run = newRun(CONTEXT_OF_THE_FIRST_STEP);
		run.Status__c = status;
		run.ActiveDeduplicationKey__c = null;
		if(status != SEL_AsyncChainExecution.STATUS_STALLED)
		{
			run.CompletedAt__c = Datetime.now();
		}
		if(status == SEL_AsyncChainExecution.STATUS_FAILED || status == SEL_AsyncChainExecution.STATUS_ABORTED)
		{
			run.FailureCategory__c = SEL_AsyncChainExecution.FAILURE_CATEGORY_STEP_EXCEPTION;
		}
		return run;
	}

	/**
	 * @description Makes a record in memory look as a kept record does: it says Encrypted, and its encrypted field holds
	 * the given real text, kept for the text its working field holds now, with the org's key.
	 *
	 * @param record The API call, API issue or chain run, not saved yet or not saved again yet.
	 * @param realText The real text to keep.
	 * @param firstMoment When the value was first kept.
	 */
	private static void makeKeptCopy(SObject record, String realText, Datetime firstMoment)
	{
		SObjectType objectType = record.getSObjectType();
		String maskedText = (String)record.get(WORKING_FIELD_BY_OBJECT.get(objectType));
		record.put(ENCRYPTED_FIELD_BY_OBJECT.get(objectType), SVC_EncryptedValue.encryptKeptValue(
				new SVC_EncryptedValue.KeptValue(record, realText, maskedText, firstMoment), SVC_EncryptedValue.readOrCreateKey()));
		record.put(PROTECTION_FIELD_BY_OBJECT.get(objectType), UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED);
	}

	/**
	 * @description Saves a record through its trigger: inserts it when it has no Id, updates it otherwise. The save runs
	 * in system mode, because the Reusable Data Protection field and the encrypted field are read-only for users, and
	 * these tests are about the save rules, not about access.
	 *
	 * @param record The record to save.
	 */
	@SuppressWarnings('PMD.KernSecurityBypassCallSite')
	private static void saveRecord(SObject record)
	{
		if(record.Id == null)
		{
			DML_Builder.newTransaction().withSystemMode().doInsert(record).execute();
		}
		else
		{
			DML_Builder.newTransaction().withSystemMode().doUpdate(record).execute();
		}
	}

	/**
	 * @description Builds outbound calls in memory, each with REQUEST_PARAMETERS (see newOutboundCall).
	 *
	 * @param count How many calls to build.
	 *
	 * @return The calls.
	 */
	private static List<ApiCall__c> newOutboundCalls(Integer count)
	{
		List<ApiCall__c> calls = new List<ApiCall__c>();
		for(Integer index = 0; index < count; index++)
		{
			calls.add(newOutboundCall(REQUEST_PARAMETERS));
		}
		return calls;
	}

	/**
	 * @description Inserts new records in one save through their trigger, in system mode (see saveRecord).
	 *
	 * @param records The records to insert.
	 */
	@SuppressWarnings('PMD.KernSecurityBypassCallSite')
	private static void insertRecords(List<SObject> records)
	{
		DML_Builder.newTransaction().withSystemMode().doInsert(records).execute();
	}

	/**
	 * @description Saves a record through its trigger and reads its stored row back.
	 *
	 * @param record The record to save.
	 *
	 * @return The stored row.
	 */
	private static SObject saveAndReadBack(SObject record)
	{
		saveRecord(record);
		return readStored(record);
	}

	/**
	 * @description Reads the stored row of a saved record, with the fields these tests check.
	 *
	 * @param record The saved record.
	 *
	 * @return The stored row.
	 */
	private static SObject readStored(SObject record)
	{
		return new StoredRecordSelector(record.getSObjectType()).findById(record.Id);
	}

	/**
	 * @description Checks that a stored record says Encrypted and that its kept value opens, for the text its working
	 * field holds now, with the org's key, and gives back the real text whole.
	 *
	 * @param stored The stored row.
	 * @param realText The real text that must have been kept.
	 * @param what What the record is, for the messages.
	 *
	 * @return The result of the opening.
	 */
	private static SVC_EncryptedValue.OpeningResult assertKept(SObject stored, String realText, String what)
	{
		SObjectType objectType = stored.getSObjectType();
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED, stored.get(PROTECTION_FIELD_BY_OBJECT.get(objectType)),
				'Expected ' + what + ' to say Encrypted');
		SVC_EncryptedValue.OpeningResult result = SVC_EncryptedValue.openKeptValue((String)stored.get(ENCRYPTED_FIELD_BY_OBJECT.get(objectType)), stored,
				WORKING_FIELD_BY_OBJECT.get(objectType), SVC_EncryptedValue.readKey());
		Assert.areEqual(SVC_EncryptedValue.OpeningOutcome.OPENED, result.outcome, 'Expected the kept value of ' + what + ' to open');
		assertSameBytes(realText, result.keptValue.realText, 'the kept value of ' + what);
		return result;
	}

	/**
	 * @description Checks that a stored record was only masked: it says Masked and its encrypted field is empty.
	 *
	 * @param stored The stored row.
	 * @param what What the record is, for the messages.
	 */
	private static void assertOnlyMasked(SObject stored, String what)
	{
		SObjectType objectType = stored.getSObjectType();
		Assert.areEqual(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED, stored.get(PROTECTION_FIELD_BY_OBJECT.get(objectType)),
				'Expected ' + what + ' to say Masked');
		Assert.isNull(stored.get(ENCRYPTED_FIELD_BY_OBJECT.get(objectType)), 'Expected the encrypted field of ' + what + ' to be empty');
	}

	/**
	 * @description Reads the fields the tests check from the stored row of one object, by record Id. The selectors these
	 * objects ship with leave the Reusable Data Protection field and the encrypted field out of their standard field
	 * list. It reads in system mode, as the shipped selectors of these objects do.
	 */
	private inherited sharing class StoredRecordSelector extends SEL_Base
	{
		/**
		 * @description The fields this selector reads.
		 */
		private final List<SObjectField> fields;

		/**
		 * @description Prepares a selector for one object that reads the fields the tests check.
		 *
		 * @param objectType The object whose rows it reads.
		 */
		private StoredRecordSelector(SObjectType objectType)
		{
			this(objectType, STORED_FIELDS_BY_OBJECT.get(objectType));
		}

		/**
		 * @description Prepares a selector for one object that reads the fields given.
		 *
		 * @param objectType The object whose rows it reads.
		 * @param fields The fields it reads.
		 */
		private StoredRecordSelector(SObjectType objectType, List<SObjectField> fields)
		{
			super(objectType);
			this.fields = fields;
		}

		/**
		 * @description Returns the fields this selector reads.
		 *
		 * @return The fields.
		 */
		public override List<SObjectField> getFields()
		{
			return fields;
		}

		/**
		 * @description Reads in system mode, so the field permissions of the running user do not decide what the test sees.
		 *
		 * @return Always true.
		 */
		public override Boolean systemModeRequired()
		{
			return true;
		}
	}

	/**
	 * @description An outbound handler for the tests that send a call through the dispatcher. It needs no triggering
	 * record, accepts any response body, and notes the value of the parameter PARAMETER_NAME it read last.
	 */
	public class KeptValueTestOutbound extends API_Outbound
	{
		/**
		 * @description Reads the call as every outbound handler does, then notes the value of the parameter
		 * PARAMETER_NAME it read.
		 *
		 * @param apiCall The call to send.
		 */
		protected override void setApiCall(ApiCall__c apiCall)
		{
			super.setApiCall(apiCall);
			parameterValueRead = inputs.get(PARAMETER_NAME);
		}

		/**
		 * @description Sets the payload types and clears the need for a triggering record.
		 */
		public override void configure()
		{
			super.configure();
			requestPayload = new DTO_Base();
			responsePayload = new DTO_Base();
			requiresTriggeringRecord = false;
		}

		/**
		 * @description Accepts any response body: the test reads the stored call, not a parsed response.
		 */
		@SuppressWarnings('PMD.EmptyStatementBlock')
		public override void parseResponse()
		{
		}
	}
}
