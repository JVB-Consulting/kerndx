// SPDX-License-Identifier: Apache-2.0
/**
 * @description Keeps a value that a masking rule hid, encrypted, so that a retry or the next step of a chain can still
 * use it. The encrypted text sits in a hidden field on the API call, API issue or chain run itself. This class owns three
 * things:
 * - The key: it reads the org's one encryption key, and makes it the first time a save needs it.
 * - Keeping: at a save, it encrypts the real text of a field that a masking rule hid (a kept value), and it empties a
 *   kept value once the record says Masked or its work ends (keepHiddenValue and applySaveRules).
 * - Reading: it checks an encrypted text before it opens it again, and opens it only for the work it belongs to.
 * This class is the only code that builds or opens an encrypted text.
 *
 * The org's key is a random 256-bit AES key, saved as Base64 text (binary data written with letters and digits) in the
 * org-level row of the protected custom setting EncryptionKey__c. Only this class reads or writes the setting. The rules
 * for the key:
 * - Only readOrCreateKey saves a row, and only when the org has no key row yet. readKey and buildRequestFingerprint
 *   never save anything, so they can be used where a save is not allowed, for example just before a callout.
 * - The key row is inserted once and never updated. Changing the key would make every value kept with the old key
 *   impossible to open. So a row that exists but holds no usable key is never replaced.
 * - A key made in this transaction is never kept in memory. Every later use reads the row again until the transaction
 *   ends, because a rollback would remove the row and the key with it.
 * - Any failure to read or make the key gives null, never an exception. The caller then masks the value instead of
 *   keeping it.
 *
 * Some words used here:
 * - A kept value is what is kept for one field of one record: its whole real text, the owner (the service name of a
 *   call or an issue, the chain name of a run), the triggering record value (the business record the work is for), a
 *   hash of the masked text that stands in the field, and the first moment (when the value was first kept, in UTC).
 * - The kept text is the kept value written as JSON.
 * - The encrypted text is the kept text encrypted with UTIL_Crypto.encryptWithIntegrity and the org's key. It has three
 *   parts: the initial value (random data that makes each encryption different), the encrypted data and a check that
 *   fails when any part was changed.
 *
 * Nothing here logs a real text or the key, or puts either in an exception message. Opening never throws: it answers
 * with an OpeningResult, and the caller decides what to tell the user.
 *
 * @see SVC_EncryptedValue_TEST
 * @see UTIL_Crypto
 *
 * @author Jason van Beukering
 *
 * @group Masking
 *
 * @date November 2026, December 2026
 *
 * @example
 * ```apex
 * Blob key = SVC_EncryptedValue.readOrCreateKey();
 * String encryptedText = SVC_EncryptedValue.encryptKeptValue(keptValue, key);
 * ```
 */
@SuppressWarnings('PMD.CognitiveComplexity,PMD.CyclomaticComplexity,PMD.ExcessiveClassLength')
public inherited sharing class SVC_EncryptedValue
{
	/**
	 * @description The number of days a kept value can be used, counted from its first moment.
	 */
	public static final Integer RETENTION_DAYS = 14;

	/**
	 * @description The name of the feature flag that turns on keeping hidden values encrypted.
	 */
	public static final String FLAG_KEEP_HIDDEN_VALUES_FOR_REUSE = 'KeepHiddenValuesForReuse_Enabled';

	/**
	 * @description The fixed text put before a parameter text when its fingerprint is made. Base64 never holds a hyphen,
	 * so no text that the check inside an encrypted text covers can start with this one.
	 */
	public static final String FINGERPRINT_PREFIX = 'request-fingerprint:';

	/**
	 * @description The text put before a masked text when its hash is made. UTIL_Crypto gives no hash for a blank
	 * text, and a masked text can be blank; with this text before it, a blank masked text has a hash too.
	 */
	private static final String MASKED_TEXT_HASH_PREFIX = 'maskedText:';

	/**
	 * @description The character that separates the parts of the encrypted text.
	 */
	private static final String PART_SEPARATOR = ':';

	/**
	 * @description The number of parts in the encrypted text: the initial value, the encrypted data and the check.
	 */
	private static final Integer PART_COUNT = 3;

	/**
	 * @description The limit given to String.split so that it keeps every part, empty parts at the end included. A
	 * text with a separator added at the end then has four parts, not three.
	 */
	private static final Integer KEEP_EVERY_PART = -1;

	/**
	 * @description How many minutes a first moment may lie ahead of now and still open. The value may have been kept by
	 * another server of the platform, and the clocks of two servers can differ slightly. A first moment further ahead
	 * than this was not written by this class, so it answers UNREADABLE.
	 */
	private static final Integer FIRST_MOMENT_CLOCK_TOLERANCE_MINUTES = 5;

	/**
	 * @description The message of the error thrown when a kept value to encrypt has no first moment or no real text.
	 * Only a developer sees it: it means the code that keeps the value has a bug.
	 */
	private static final String INCOMPLETE_KEPT_VALUE_MESSAGE = 'A kept value needs a first moment and a real text before it is encrypted.';

	/**
	 * @description The object of each kind of record a value is kept for, with the field that names its owner: the
	 * service name of an API call or an API issue, the chain name of a chain run.
	 */
	private static final Map<SObjectType, SObjectField> OWNER_FIELDS_BY_OBJECT = new Map<SObjectType, SObjectField>
	{
			ApiCall__c.SObjectType => ApiCall__c.ServiceName__c,
			ApiIssue__c.SObjectType => ApiIssue__c.ServiceName__c,
			AsyncChainExecution__c.SObjectType => AsyncChainExecution__c.ChainName__c
	};

	/**
	 * @description The field that holds the triggering record value of each object that has one: an API call and an API
	 * issue. A chain run has none, so its value is always blank.
	 */
	private static final Map<SObjectType, SObjectField> TRIGGERING_RECORD_FIELDS_BY_OBJECT = new Map<SObjectType, SObjectField>
	{
			ApiCall__c.SObjectType => ApiCall__c.TriggeringRecordId__c,
			ApiIssue__c.SObjectType => ApiIssue__c.TriggeringRecordId__c
	};

	/**
	 * @description The place named in the warnings this class logs about the key and about a kept value it refused.
	 */
	public static final String LOG_LOCATION = SVC_EncryptedValue.class.getName();

	/**
	 * @description The length of a 256-bit key, in bytes. A row whose text does not decode to this length holds no
	 * usable key.
	 */
	private static final Integer KEY_LENGTH_IN_BYTES = 32;

	/**
	 * @description The warning logged when the key row exists but does not hold a 256-bit key. It never holds the
	 * row's text.
	 */
	private static final String WARNING_KEY_UNREADABLE = 'The encryption key row does not hold a 256-bit key, so no value can be kept encrypted.';

	/**
	 * @description The warning logged when the key could not be read or made. The name of the error type follows it,
	 * never the error's message, which could quote the row's text.
	 */
	private static final String WARNING_KEY_NOT_AVAILABLE = 'The encryption key could not be read or made, so no value can be kept encrypted. Error type: ';

	/**
	 * @description The warning logged when readRealText refuses a kept value. The first value is the record's Id, the
	 * second says why. It never holds any text of the record.
	 */
	public static final String WARNING_KEPT_VALUE_REFUSED = 'The kept value of the record {0} was refused, because {1}.';

	/**
	 * @description The text put after a refusal warning when an error made the kept value unreadable. The name of the
	 * error type follows it, never the error's message.
	 */
	private static final String WARNING_ERROR_TYPE = ' Error type: ';

	/**
	 * @description Why a kept value was refused: the days it can be used for (RETENTION_DAYS) have passed.
	 */
	public static final String REFUSAL_PERIOD_ENDED = 'the days it can be used for have passed';

	/**
	 * @description Why a kept value was refused: it does not belong to this record. Its encrypted field is empty, the
	 * record has no Id to read it by, or the encrypted text was changed, is damaged or was kept for other work.
	 */
	public static final String REFUSAL_NOT_OF_THIS_RECORD = 'it does not belong to this record';

	/**
	 * @description Why a kept value was refused: the org has no encryption key that can be read.
	 */
	public static final String REFUSAL_KEY_MISSING = 'the encryption key is missing';

	/**
	 * @description Why a kept value was refused: masking is switched off for the object the real text would be put
	 * into, so a later save could store the real text where anyone can read it.
	 */
	public static final String REFUSAL_MASKING_OFF = 'masking is switched off for the object the value would be put into';

	/**
	 * @description The key read from a row that this transaction did not try to insert. Such a row was saved by an
	 * earlier transaction, so a rollback of this one cannot remove it, and the key can be kept for the rest of the
	 * transaction. It stays null once this transaction has tried to insert a key.
	 */
	private static Blob heldKey;

	/**
	 * @description True once this transaction has tried to insert the key row. From then on, every read asks the
	 * database again, because the inserted row disappears if the transaction is rolled back.
	 */
	private static Boolean hasTriedToInsertKey = false;

	/**
	 * @description True when a read of the key row in this transaction worked and found no row. Later reads then answer
	 * "no key" without a query, so an org that never kept a value pays one query per transaction at most. It is cleared
	 * when this transaction tries to insert a key.
	 */
	private static Boolean hasFoundNoKeyRow = false;

	/**
	 * @description The org's key, read or made by the first hand-over of a before event that needs it, and used by the
	 * later hand-overs of the same event. applySaveRules lets it go at the end of the event. When the masking step
	 * throws, applySaveRules does not run, and the key stays held until the transaction ends.
	 */
	private static Blob keyForThisSaveEvent;

	/**
	 * @description True once the key was read in the current save event, even when the read found no key. The later
	 * hand-overs of the event then use the same answer without a query.
	 */
	private static Boolean hasReadKeyForThisSaveEvent = false;

	/**
	 * @description The fields of each object whose real text is kept: the working field, the encrypted field, the
	 * Reusable Data Protection field, the status field and the statuses that end the record's work.
	 */
	private static final Map<SObjectType, KeptValueFields> KEPT_VALUE_FIELDS_BY_OBJECT = new Map<SObjectType, KeptValueFields>
	{
			ApiCall__c.SObjectType => new KeptValueFields(ApiCall__c.RequestParameters__c, ApiCall__c.HiddenRequestParameters__c,
					ApiCall__c.ReusableDataProtection__c, ApiCall__c.Status__c,
					new Set<String> {SEL_ApiCall.STATUS_COMPLETED, SEL_ApiCall.STATUS_FAILED, SEL_ApiCall.STATUS_ABORTED}),
			ApiIssue__c.SObjectType => new KeptValueFields(ApiIssue__c.RequestParameters__c, ApiIssue__c.HiddenRequestParameters__c,
					ApiIssue__c.ReusableDataProtection__c, ApiIssue__c.Status__c, new Set<String> {SEL_ApiIssue.STATUS_RESOLVED}),
			AsyncChainExecution__c.SObjectType => new KeptValueFields(AsyncChainExecution__c.ContextData__c, AsyncChainExecution__c.HiddenContextData__c,
					AsyncChainExecution__c.ReusableDataProtection__c, AsyncChainExecution__c.Status__c,
					new Set<String> {SEL_AsyncChainExecution.STATUS_COMPLETED, SEL_AsyncChainExecution.STATUS_ABORTED})
	};

	/**
	 * @description What came of an attempt to open a kept value.
	 */
	public enum OpeningOutcome
	{
		/**
		 * @description Every check passed and the period has not ended. The real text can be used.
		 */
		OPENED,
		/**
		 * @description The encrypted text is genuine and belongs to the record, but the days it can be used for have
		 * passed. The real text must not be used.
		 */
		EXPIRED,
		/**
		 * @description The encrypted text cannot be trusted or does not belong to the record: it was changed, it names
		 * another owner or triggering record, the masked text in the field changed, the key is missing or wrong, or
		 * something in it is missing or of the wrong kind. The real text must not be used.
		 */
		UNREADABLE
	}

	/**
	 * @description Encrypts a kept value with the key given.
	 *
	 * A kept value with no first moment, or with no real text, is refused with an IllegalArgumentException. Such a value
	 * could never open again, so the error shows the bug at the save instead of later, when the value is needed.
	 *
	 * @param keptValue The kept value to encrypt.
	 * @param key The org's 256-bit key.
	 *
	 * @return The encrypted text, in three parts, to save in the record's encrypted field.
	 *
	 * @throws IllegalArgumentException When the kept value is missing, has no first moment, or has no real text.
	 *
	 * @example
	 * ```apex
	 * String encryptedText = SVC_EncryptedValue.encryptKeptValue(keptValue, key);
	 * ```
	 */
	public static String encryptKeptValue(KeptValue keptValue, Blob key)
	{
		if(keptValue?.firstMoment == null || keptValue.realText == null)
		{
			throw new IllegalArgumentException(INCOMPLETE_KEPT_VALUE_MESSAGE);
		}
		return UTIL_Crypto.encryptWithIntegrity(key, buildKeptText(keptValue));
	}

	/**
	 * @description Opens an encrypted text for a record, and checks it first. The answer is OPENED only when all of
	 * these hold:
	 * - the encrypted text is genuine (see decryptKeptText): well formed, its check passes with the key, the kept text
	 *   is whole, and its first moment is not more than five minutes later than now;
	 * - the owner inside is the record's service name (a call or an issue) or chain name (a run), and that name is not
	 *   blank;
	 * - the triggering record value inside is the record's TriggeringRecordId__c. A blank value is compared as blank,
	 *   and a run has none;
	 * - the hash of the masked text inside equals the hash of the text that stands in the working field now.
	 *
	 * Any doubt answers UNREADABLE. Only then is the period checked: when the first moment plus RETENTION_DAYS is not
	 * later than now, the answer is EXPIRED.
	 *
	 * The record needs no Id: the encrypted text is tied to the work (the owner and the triggering record), not to the
	 * row it sits on, so it opens on the copies the framework makes. Texts are compared exactly, letter case included.
	 * This method never throws. When an error made the answer UNREADABLE, the answer names the kind of error, never its
	 * message, so the caller can log it with the record's Id.
	 *
	 * @param encryptedText The encrypted text from the record's encrypted field.
	 * @param record The record the value was kept for, with its owner field, its triggering record field and its working
	 * field loaded.
	 * @param workingField The field whose text the masked-text hash is checked against.
	 * @param key The org's 256-bit key, or null when the org has none.
	 *
	 * @return The outcome; only when it is OPENED, the kept value; only when an error made it UNREADABLE, the kind of
	 * that error.
	 *
	 * @example
	 * ```apex
	 * SVC_EncryptedValue.OpeningResult result = SVC_EncryptedValue.openKeptValue(encryptedText, apiCall, ApiCall__c.RequestParameters__c, key);
	 * ```
	 */
	public static OpeningResult openKeptValue(String encryptedText, SObject record, SObjectField workingField, Blob key)
	{
		try
		{
			KeptValue keptValue = decryptKeptText(encryptedText, key);
			if(keptValue == null || !isKeptValueOfRecord(keptValue, record, workingField))
			{
				return new OpeningResult(OpeningOutcome.UNREADABLE, null, null);
			}
			if(keptValue.firstMoment.addDays(RETENTION_DAYS) <= Datetime.now())
			{
				return new OpeningResult(OpeningOutcome.EXPIRED, null, null);
			}
			return new OpeningResult(OpeningOutcome.OPENED, keptValue, null);
		}
		catch(Exception openingFailure)
		{
			return new OpeningResult(OpeningOutcome.UNREADABLE, null, openingFailure.getTypeName());
		}
	}

	/**
	 * @description Builds the hash that ties a kept real text to the masked text that stands in its field: the SHA-256
	 * hash, as lower-case hexadecimal, of MASKED_TEXT_HASH_PREFIX followed by the masked text. A missing masked text is
	 * read as the empty text, so every kept value has a hash. A field whose text no longer gives this hash was changed
	 * after its value was kept.
	 *
	 * White space at the start and the end of the masked text (spaces, tabs, line ends) is removed before the hash is
	 * made. The platform removes white space at the end of some long text fields when it saves them. So the masked text
	 * in memory and the masked text read back from the saved field give the same hash.
	 *
	 * @param maskedText The text the field holds in place of its real text.
	 *
	 * @return The hash, 64 hexadecimal characters.
	 *
	 * @example
	 * ```apex
	 * Boolean isSameMask = keptValue.maskedTextHash == SVC_EncryptedValue.buildMaskedTextHash(apiCall.RequestParameters__c);
	 * ```
	 */
	public static String buildMaskedTextHash(String maskedText)
	{
		return UTIL_Crypto.generateSHA256Hash(MASKED_TEXT_HASH_PREFIX + (maskedText ?? UTIL_String.EMPTY).trim());
	}

	/**
	 * @description Builds the fingerprint of a request's parameter text with the org's key, so the same request always
	 * gets the same fingerprint and nobody without the key can test a guess against it. The text is trimmed, because the
	 * platform trims a saved field, and FINGERPRINT_PREFIX is put in front. The HMAC-SHA256 hash (a hash made with a
	 * secret key) is written as hexadecimal and cut to the length of ApiIssue__c.RequestParametersHash__c.
	 *
	 * It reads the key as readKey does and never makes one. A blank text, an org with no key and a key that cannot be
	 * read all give null.
	 *
	 * @param requestParameters The request's parameter text, as the handler writes it.
	 *
	 * @return The fingerprint, or null.
	 *
	 * @example
	 * ```apex
	 * String fingerprint = SVC_EncryptedValue.buildRequestFingerprint(apiCall.RequestParameters__c);
	 * ```
	 */
	public static String buildRequestFingerprint(String requestParameters)
	{
		return String.isBlank(requestParameters) ? null : buildRequestFingerprint(requestParameters, findKey().key);
	}

	/**
	 * @description Returns the org's encryption key, or null when the org has none or the row cannot be read. It never
	 * saves anything and never makes a key.
	 *
	 * @return The 256-bit key, or null.
	 *
	 * @example
	 * ```apex
	 * Blob key = SVC_EncryptedValue.readKey();
	 * ```
	 */
	public static Blob readKey()
	{
		return findKey().key;
	}

	/**
	 * @description Returns the org's encryption key, and makes it first when the org has no key row. Call it once per
	 * save, from a before trigger of that save. A before trigger may save a record of another object, so the key row can
	 * be inserted there.
	 *
	 * The method inserts one org-level row with a new random key only when the read worked and found no row. A row that
	 * exists but holds no usable key, or a read that failed, gives null and saves nothing.
	 *
	 * Two saves at the same time can both find no row and both insert one. The platform then refuses the second insert
	 * as a duplicate, or because the first save holds a lock on the row. That refusal is expected and is not an error.
	 *
	 * So the method never trusts the key it tried to insert: whatever the insert answered, it reads the row again and
	 * returns the key the row holds. Both saves then use the same key.
	 *
	 * @return The 256-bit key, or null when it can be neither read nor made.
	 *
	 * @example
	 * ```apex
	 * Blob key = SVC_EncryptedValue.readOrCreateKey();
	 * ```
	 */
	public static Blob readOrCreateKey()
	{
		KeyReading reading = findKey();
		if(reading.isRowMissing)
		{
			hasTriedToInsertKey = true;
			return insertKeyRowAndReadItBack();
		}
		return reading.key;
	}

	/**
	 * @description Keeps the real text of a working field in which a masking rule hid a value in this save. The masker
	 * calls it at the end of its pass over one record, in a before insert or a before update, once every field of the
	 * record is masked. It gives the text as it arrived and the Reusable Data Protection value the record arrived with.
	 *
	 * Only the request parameters of an API call or an API issue and the context of a chain run are kept. For any other
	 * field nothing happens. The record is only masked (it keeps the value Masked that the masker set) when:
	 * - it arrived saying Masked, or it is new and arrived saying Encrypted. Its text is then already a mask: a copy the
	 *   framework made, or parameters the handler masked before the save;
	 * - its work ends in this save (see applySaveRules);
	 * - it is an inbound call or an inbound issue;
	 * - the switch FLAG_KEEP_HIDDEN_VALUES_FOR_REUSE is off and the record has no kept value yet;
	 * - the key can be neither read nor made;
	 * - its old kept value fails the check against tampering, so its first moment cannot be trusted;
	 * - the encrypted text would not fit the encrypted field.
	 *
	 * Otherwise the text is encrypted with the record's owner, its triggering record, the hash of the mask now in the
	 * field and the first moment: the first moment of the old kept value when the record has one, otherwise now. The
	 * encrypted text goes in the record's encrypted field, and the record says Encrypted. An API issue also gets the
	 * keyed fingerprint of the text (see buildRequestFingerprint) in place of the hash it came with.
	 *
	 * The key is read or made once in a save event and held until applySaveRules lets it go. The real text is not held
	 * once the method returns.
	 *
	 * @param record The API call, API issue or chain run being saved.
	 * @param workingField The field in which a rule hid a value.
	 * @param arrivingText The field's text as it arrived, before it was masked.
	 * @param arrivingProtection The record's Reusable Data Protection value as it arrived, before it was masked.
	 *
	 * @example
	 * ```apex
	 * SVC_EncryptedValue.keepHiddenValue(apiCall, ApiCall__c.RequestParameters__c, arrivingText, arrivingProtection);
	 * ```
	 */
	public static void keepHiddenValue(SObject record, SObjectField workingField, String arrivingText, String arrivingProtection)
	{
		KeptValueFields fields = KEPT_VALUE_FIELDS_BY_OBJECT.get(record.getSObjectType());
		if(fields?.workingField != workingField || !canKeepValueOf(record, fields, arrivingProtection))
		{
			return;
		}

		Blob key = readKeyForThisSaveEvent(true);
		String encryptedText = encryptRealText(record, fields, arrivingText, key);
		if(encryptedText == null)
		{
			return;
		}

		record.put(fields.encryptedField, encryptedText);
		record.put(fields.protectionField, UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED);
		if(record.getSObjectType() == ApiIssue__c.SObjectType)
		{
			record.put(ApiIssue__c.RequestParametersHash__c, buildRequestFingerprint(arrivingText, key));
		}
	}

	/**
	 * @description Applies the rules for a kept value at the end of every before insert and before update of API
	 * calls, API issues and chain runs. The trigger dispatcher calls it after the masking step, also when the object's
	 * trigger is bypassed and when masking is off. It reads only the records of the save, new and stored, and for each
	 * new record:
	 * - a record that says Encrypted and whose work ends in this save (a call saved Completed, Failed or Aborted, an
	 *   issue saved Resolved, a run saved Completed or Aborted) says Masked;
	 * - a chain run that says Encrypted and gets a new context while its encrypted field is unchanged keeps the new
	 *   context, with the first moment of the old kept value. When it cannot be kept (no key, too long, or an old kept
	 *   value that fails its check) the run says Masked;
	 * - last, a record that does not say Encrypted has its encrypted field emptied.
	 *
	 * Then it lets go of the key read for this save event, whatever the event.
	 *
	 * @param operation The trigger operation being run; only a before insert or a before update changes anything.
	 * @param newRecords The records about to be saved.
	 * @param oldRecords The stored rows of the same records; null for an insert.
	 *
	 * @example
	 * ```apex
	 * SVC_EncryptedValue.applySaveRules(TriggerOperation.BEFORE_UPDATE, Trigger.new, Trigger.old);
	 * ```
	 */
	public static void applySaveRules(TriggerOperation operation, List<SObject> newRecords, List<SObject> oldRecords)
	{
		try
		{
			Boolean isBeforeSave = operation == TriggerOperation.BEFORE_INSERT || operation == TriggerOperation.BEFORE_UPDATE;
			KeptValueFields fields = isBeforeSave && newRecords?.isEmpty() == false ? KEPT_VALUE_FIELDS_BY_OBJECT.get(newRecords[0].getSObjectType()) : null;
			if(fields == null)
			{
				return;
			}

			Map<Id, SObject> oldRecordsById = new Map<Id, SObject>(oldRecords ?? new List<SObject>());
			for(SObject newRecord : newRecords)
			{
				applySaveRulesToRecord(newRecord, oldRecordsById.get(newRecord.Id), fields);
			}
		}
		finally
		{
			keyForThisSaveEvent = null;
			hasReadKeyForThisSaveEvent = false;
		}
	}

	/**
	 * @description Returns the real text kept for the working field of a record that says Encrypted, or refuses it.
	 * UTIL_FrameworkMasker.readWorkingFieldValue calls it, and nothing else does: it is the only code that opens a kept
	 * value for use.
	 *
	 * It takes the encrypted text from the record in hand. When the record was read without its encrypted field, it
	 * reads that field by the record's Id. A field that was read and is empty is not read again. It can make two
	 * queries: the read of the encrypted field by Id, and the first read of the org's key in a transaction.
	 *
	 * It returns the real text only when all of these hold, checked in this order:
	 * - the encrypted text is not empty. A record with no Id that lacks the field has none;
	 * - masking is on for the object the real text is put into: an API call for a call and for an issue, a chain run for
	 *   a run. This needs the masking framework switched on and a trigger setting of that object that asks for masking.
	 *   Otherwise a later save could store the real text where anyone can read it;
	 * - the org has an encryption key that can be read;
	 * - openKeptValue opens the encrypted text: it is genuine, it belongs to the record, and the days it can be used for
	 *   (RETENTION_DAYS) have not passed.
	 *
	 * Any other answer throws a UTIL_Exceptions.HiddenValueException with the reason NO_LONGER_USABLE and the label
	 * HiddenValue_NoLongerUsableReason, and logs one warning. The warning names the record's Id and why: the days have
	 * passed, the value does not belong to this record, the key is missing, or masking is off. It never holds any text.
	 *
	 * A field other than the record's working field has no kept value. It is refused with the reason MASKED and the
	 * label HiddenValue_Reason, with no warning, as a field of a Masked record is.
	 *
	 * @param record The API call, API issue or chain run, which says Encrypted.
	 * @param workingField The field to read: the request parameters of a call or an issue, the context of a run.
	 *
	 * @return The real text.
	 *
	 * @throws UTIL_Exceptions.HiddenValueException When the kept value cannot be used, or the field has no kept value.
	 *
	 * @example
	 * ```apex
	 * String realText = SVC_EncryptedValue.readRealText(apiCall, ApiCall__c.RequestParameters__c);
	 * ```
	 */
	public static String readRealText(SObject record, SObjectField workingField)
	{
		KeptValueFields fields = KEPT_VALUE_FIELDS_BY_OBJECT.get(record.getSObjectType());
		if(fields?.workingField != workingField)
		{
			throw new UTIL_Exceptions.HiddenValueException(System.Label.HiddenValue_Reason, UTIL_Exceptions.HiddenValueReason.MASKED);
		}

		String encryptedText = findEncryptedText(record, fields);
		if(String.isBlank(encryptedText))
		{
			throw refuseKeptValue(record, REFUSAL_NOT_OF_THIS_RECORD, null);
		}
		if(!isMaskingOnFor(findDestinationObjectType(record.getSObjectType())))
		{
			throw refuseKeptValue(record, REFUSAL_MASKING_OFF, null);
		}
		Blob key = readKey();
		if(key == null)
		{
			throw refuseKeptValue(record, REFUSAL_KEY_MISSING, null);
		}

		OpeningResult result = openKeptValue(encryptedText, record, workingField, key);
		if(result.outcome == OpeningOutcome.OPENED)
		{
			return result.keptValue.realText;
		}
		throw refuseKeptValue(record, result.outcome == OpeningOutcome.EXPIRED ? REFUSAL_PERIOD_ENDED : REFUSAL_NOT_OF_THIS_RECORD, result.failureTypeName);
	}

	/**
	 * @description Puts the stored encrypted field on the records of a list that lack it, with one query for all of
	 * them, so that readRealText does not read it again for each record. Nothing is saved.
	 *
	 * A record gets the field when it has an Id, says Encrypted and was read or built without its encrypted field. A
	 * field that was read or set is left as it is, even when it is empty. A record whose stored row is gone gets an empty
	 * field, so its value is refused when it is read.
	 *
	 * The records are of one object: API calls, API issues or chain runs. Their Reusable Data Protection field must be
	 * readable (UTIL_FrameworkMasker.loadReusableDataProtection loads it first for a list of calls). The query runs in
	 * system mode and ignores record sharing. When no record lacks the field, no query runs.
	 *
	 * @param records The records handed to the framework; null items are skipped.
	 *
	 * @example
	 * ```apex
	 * SVC_EncryptedValue.loadEncryptedFields(apiCalls);
	 * ```
	 */
	public static void loadEncryptedFields(List<SObject> records)
	{
		List<SObject> recordsLackingTheField = new List<SObject>();
		Set<Id> recordIds = new Set<Id>();
		KeptValueFields fields;
		for(SObject record : records)
		{
			fields = record == null ? null : KEPT_VALUE_FIELDS_BY_OBJECT.get(record.getSObjectType());
			if(record?.Id != null && fields != null && !record.isSet(fields.encryptedField)
					&& UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED.equals(record.get(fields.protectionField)))
			{
				recordsLackingTheField.add(record);
				recordIds.add(record.Id);
			}
		}
		if(recordIds.isEmpty())
		{
			return;
		}

		SObjectType objectType = recordsLackingTheField[0].getSObjectType();
		fields = KEPT_VALUE_FIELDS_BY_OBJECT.get(objectType);
		Map<Id, SObject> storedRecordsById = new Map<Id, SObject>(findStoredEncryptedFields(objectType, recordIds));
		for(SObject record : recordsLackingTheField)
		{
			record.put(fields.encryptedField, storedRecordsById.get(record.Id)?.get(fields.encryptedField));
		}
	}

	/**
	 * @description Copies the three fields of a kept value from one record to another, as they are: the working field
	 * (the masked text), the Reusable Data Protection field and the encrypted field. Nothing is opened or decrypted, so
	 * the copy can be read only where its service name, its triggering record and its mask match. Every copy the
	 * framework makes of a call or an issue goes through this method.
	 *
	 * A source read from the database without its working field or its Reusable Data Protection field throws an
	 * SObjectException, so a copy never loses the fact that its text is a mask. A source read without its encrypted field
	 * gives the copy an empty encrypted field: the copy is then refused when it is read, and its mask is never sent.
	 *
	 * @param source The API call or API issue to copy from.
	 * @param target The API call or API issue to copy to.
	 *
	 * @example
	 * ```apex
	 * SVC_EncryptedValue.copyHiddenValueFields(apiCall, apiIssue);
	 * ```
	 */
	public static void copyHiddenValueFields(SObject source, SObject target)
	{
		KeptValueFields sourceFields = KEPT_VALUE_FIELDS_BY_OBJECT.get(source.getSObjectType());
		KeptValueFields targetFields = KEPT_VALUE_FIELDS_BY_OBJECT.get(target.getSObjectType());
		target.put(targetFields.workingField, source.get(sourceFields.workingField));
		target.put(targetFields.protectionField, source.get(sourceFields.protectionField));
		target.put(targetFields.encryptedField, source.isSet(sourceFields.encryptedField) ? source.get(sourceFields.encryptedField) : null);
	}

	/**
	 * @description Finds the encrypted text of a record: from the record in hand when its encrypted field was read or
	 * set, even when it is empty, or else from its stored row, read by its Id.
	 *
	 * @param record The API call, API issue or chain run.
	 * @param fields The kept-value fields of the record's object.
	 *
	 * @return The encrypted text, or null when there is none, when the record has no Id to read it by, or when its row
	 * is gone.
	 */
	private static String findEncryptedText(SObject record, KeptValueFields fields)
	{
		if(record.isSet(fields.encryptedField))
		{
			return (String)record.get(fields.encryptedField);
		}
		if(record.Id == null)
		{
			return null;
		}

		List<SObject> storedRecords = findStoredEncryptedFields(record.getSObjectType(), new Set<Id> {record.Id});
		return storedRecords.isEmpty() ? null : (String)storedRecords[0].get(fields.encryptedField);
	}

	/**
	 * @description Reads the encrypted field of stored records by their Ids, through the selector of their object.
	 *
	 * @param objectType The object of the records: an API call, an API issue or a chain run.
	 * @param recordIds The Ids of the records.
	 *
	 * @return The records found, each with its Id and its encrypted field only.
	 */
	private static List<SObject> findStoredEncryptedFields(SObjectType objectType, Set<Id> recordIds)
	{
		if(objectType == ApiCall__c.SObjectType)
		{
			return new SEL_ApiCall().findEncryptedFieldsById(recordIds);
		}
		if(objectType == ApiIssue__c.SObjectType)
		{
			return new SEL_ApiIssue().findEncryptedFieldsById(recordIds);
		}
		return new SEL_AsyncChainExecution().findEncryptedFieldsById(recordIds);
	}

	/**
	 * @description Finds the object whose records the real text of a record is put into when it is read: a chain run for
	 * a run, an API call for a call and for an issue (a Retry of an issue sends its text in a new call).
	 *
	 * @param objectType The object of the record whose kept value is read.
	 *
	 * @return The object the real text is put into.
	 */
	private static SObjectType findDestinationObjectType(SObjectType objectType)
	{
		return objectType == AsyncChainExecution__c.SObjectType ? objectType : ApiCall__c.SObjectType;
	}

	/**
	 * @description Says whether masking is on for an object, by the same two checks the trigger dispatcher makes before
	 * it masks a save: the masking framework is switched on, and a trigger setting of the object asks for masking.
	 *
	 * @param objectType The object the real text is put into.
	 *
	 * @return True when a save of that object is masked.
	 */
	private static Boolean isMaskingOnFor(SObjectType objectType)
	{
		return UTIL_FrameworkMasker.isMaskingEnabled && SEL_TriggerAction.shouldApplyMaskingFor(UTIL_SObjectDescribe.getObjectNameFromType(objectType));
	}

	/**
	 * @description Logs one warning that a kept value was refused, and builds the refusal to throw. The warning names
	 * the record's Id and why, and the type of the error when an error made the value unreadable. It never holds any
	 * text of the record.
	 *
	 * @param record The record whose kept value was refused.
	 * @param reason Why it was refused: one of the REFUSAL_ texts.
	 * @param errorTypeName The type of the error that made the value unreadable, or null.
	 *
	 * @return The exception to throw, with the reason NO_LONGER_USABLE.
	 */
	private static UTIL_Exceptions.HiddenValueException refuseKeptValue(SObject record, String reason, String errorTypeName)
	{
		String warning = String.format(WARNING_KEPT_VALUE_REFUSED, new List<Object> {record.Id, reason});
		LOG_Builder.build()
				.warn(errorTypeName == null ? warning : warning + WARNING_ERROR_TYPE + errorTypeName)
				.forRecord(record.Id)
				.emitAt(LOG_LOCATION);
		return new UTIL_Exceptions.HiddenValueException(System.Label.HiddenValue_NoLongerUsableReason, UTIL_Exceptions.HiddenValueReason.NO_LONGER_USABLE);
	}

	/**
	 * @description Says whether the real text of a record may be kept, from what the record says. The first two checks
	 * read the value the record arrived with: a record that arrived Masked, or a new record that arrived Encrypted,
	 * carries a mask and never a real text.
	 *
	 * @param record The record being saved.
	 * @param fields The kept-value fields of the record's object.
	 * @param arrivingProtection The record's Reusable Data Protection value as it arrived.
	 *
	 * @return True when nothing about the record stops its value from being kept.
	 */
	private static Boolean canKeepValueOf(SObject record, KeptValueFields fields, String arrivingProtection)
	{
		if(UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED.equals(arrivingProtection))
		{
			return false;
		}
		if(record.Id == null && UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED.equals(arrivingProtection))
		{
			return false;
		}
		if(fields.isAtItsEnd(record))
		{
			return false;
		}
		if(UTIL_FrameworkMasker.isInboundRecord(record))
		{
			return false;
		}
		return UTIL_FeatureFlag.isEnabled(FLAG_KEEP_HIDDEN_VALUES_FOR_REUSE) || String.isNotBlank((String)record.get(fields.encryptedField));
	}

	/**
	 * @description Returns the key for the current save event, and reads it only the first time the event needs it. A
	 * save of many records with a hidden value then reads the key once, even in the transaction that makes it.
	 *
	 * @param mayCreateKey True to make the key when the org has none (a value newly hidden in this save); false only to
	 * read it (a run's changed context, which needs the key its old value was kept with).
	 *
	 * @return The key, or null when it can be neither read nor made.
	 */
	@SuppressWarnings('PMD.AvoidBooleanMethodParameters')
	private static Blob readKeyForThisSaveEvent(Boolean mayCreateKey)
	{
		if(!hasReadKeyForThisSaveEvent)
		{
			keyForThisSaveEvent = mayCreateKey ? readOrCreateKey() : readKey();
			hasReadKeyForThisSaveEvent = true;
		}
		return keyForThisSaveEvent;
	}

	/**
	 * @description Encrypts the real text of a record's working field, for the mask the field holds now. The first
	 * moment is taken from the record's old kept value when it has one.
	 *
	 * @param record The record being saved.
	 * @param fields The kept-value fields of the record's object.
	 * @param realText The real text to keep.
	 * @param key The org's key, or null when there is none.
	 *
	 * @return The encrypted text, or null when there is no key, when the old kept value cannot be opened, or when the
	 * encrypted text would not fit the encrypted field.
	 */
	private static String encryptRealText(SObject record, KeptValueFields fields, String realText, Blob key)
	{
		if(key == null)
		{
			return null;
		}
		Datetime firstMoment = findFirstMoment((String)record.get(fields.encryptedField), key);
		if(firstMoment == null)
		{
			return null;
		}
		String encryptedText = encryptKeptValue(new KeptValue(record, realText, (String)record.get(fields.workingField), firstMoment), key);
		return encryptedText.length() > UTIL_SObjectDescribe.getCachedFieldDescribe(fields.encryptedField).getLength() ? null : encryptedText;
	}

	/**
	 * @description Finds the first moment for a value kept again: the first moment inside the old kept value, so its
	 * period does not start again, or now when there is no old kept value. The old value is opened with the check
	 * against tampering alone. Its owner, its triggering record and the hash of its mask are not checked, because the
	 * working field already holds the new text.
	 *
	 * @param oldEncryptedText The encrypted text the record holds before this save; may be blank.
	 * @param key The org's key.
	 *
	 * @return The first moment, or null when the old kept value fails its check.
	 */
	private static Datetime findFirstMoment(String oldEncryptedText, Blob key)
	{
		if(String.isBlank(oldEncryptedText))
		{
			return Datetime.now();
		}
		try
		{
			return decryptKeptText(oldEncryptedText, key)?.firstMoment;
		}
		catch(Exception openingFailure)
		{
			return null;
		}
	}

	/**
	 * @description Applies the rules of applySaveRules to one record of the save.
	 *
	 * @param newRecord The record about to be saved.
	 * @param oldRecord Its stored row; null for an insert.
	 * @param fields The kept-value fields of the record's object.
	 */
	private static void applySaveRulesToRecord(SObject newRecord, SObject oldRecord, KeptValueFields fields)
	{
		Boolean isEncrypted = UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED.equals(newRecord.get(fields.protectionField));
		if(isEncrypted && fields.isAtItsEnd(newRecord))
		{
			newRecord.put(fields.protectionField, UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED);
		}
		else if(isEncrypted && hasRunContextChangedWithNothingKept(newRecord, oldRecord, fields))
		{
			keepChangedRunContext(newRecord, fields);
		}

		if(!UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_ENCRYPTED.equals(newRecord.get(fields.protectionField)))
		{
			newRecord.put(fields.encryptedField, null);
		}
	}

	/**
	 * @description Says whether a chain run gets a new context in this save that nothing kept: its context differs from
	 * the stored one, and its encrypted field is the stored one. A context the masker kept in this save has a new
	 * encrypted text, so it is not kept twice.
	 *
	 * A run saved with a blank context keeps its old encrypted context, and the next read refuses it.
	 *
	 * @param newRecord The record about to be saved.
	 * @param oldRecord Its stored row; null for an insert.
	 * @param fields The kept-value fields of the record's object.
	 *
	 * @return True for a run whose new context must be kept.
	 */
	private static Boolean hasRunContextChangedWithNothingKept(SObject newRecord, SObject oldRecord, KeptValueFields fields)
	{
		return newRecord.getSObjectType() == AsyncChainExecution__c.SObjectType
				&& oldRecord != null
				&& String.isNotBlank((String)newRecord.get(fields.workingField))
				&& !isSameText(newRecord.get(fields.workingField), oldRecord.get(fields.workingField))
				&& isSameText(newRecord.get(fields.encryptedField), oldRecord.get(fields.encryptedField));
	}

	/**
	 * @description Keeps the new context of a chain run, in place of its old kept value. The key is only read, never
	 * made: the old value was kept with the org's key. When the context cannot be kept, the run says Masked.
	 *
	 * @param run The chain run about to be saved.
	 * @param fields The kept-value fields of a chain run.
	 */
	private static void keepChangedRunContext(SObject run, KeptValueFields fields)
	{
		String encryptedText = encryptRealText(run, fields, (String)run.get(fields.workingField), readKeyForThisSaveEvent(false));
		if(encryptedText == null)
		{
			run.put(fields.protectionField, UTIL_FrameworkMasker.REUSABLE_DATA_PROTECTION_MASKED);
			return;
		}
		run.put(fields.encryptedField, encryptedText);
	}

	/**
	 * @description Compares two texts exactly, letter case included. Two missing texts are the same.
	 *
	 * @param first The first text.
	 * @param second The second text.
	 *
	 * @return True when both are missing or both hold the same characters.
	 */
	private static Boolean isSameText(Object first, Object second)
	{
		return first == null ? second == null : ((String)first).equals(second);
	}

	/**
	 * @description Builds the keyed fingerprint of a parameter text with the key given (see the public form).
	 *
	 * @param requestParameters The request's parameter text.
	 * @param key The org's key, or null.
	 *
	 * @return The fingerprint, or null for a blank text or no key.
	 */
	private static String buildRequestFingerprint(String requestParameters, Blob key)
	{
		return String.isBlank(requestParameters) || key == null
				? null
				: UTIL_Crypto.generateKeyedSHA256Hash(key, FINGERPRINT_PREFIX + requestParameters.trim()).left(SEL_ApiIssue.REQUEST_PARAMETERS_HASH_LENGTH);
	}

	/**
	 * @description Checks an encrypted text and opens it into a kept value, without looking at any record.
	 *
	 * The text must have exactly three parts, two separators and no more, each part written in Base64 exactly as Base64
	 * writes its bytes (no missing padding, no changed spare bits). The check part is not covered by the check itself, so
	 * this shape test is what refuses a text with a separator added at the end, padding taken away, or spare bits changed.
	 *
	 * Then the check must pass with the key, the kept text must be whole, and its first moment must not lie more than
	 * FIRST_MOMENT_CLOCK_TOLERANCE_MINUTES ahead of now.
	 *
	 * An error, such as a failed check or a missing key, is thrown to the caller.
	 *
	 * @param encryptedText The encrypted text.
	 * @param key The org's 256-bit key.
	 *
	 * @return The kept value, or null when the text is not well formed, not whole, or its first moment lies too far
	 * ahead.
	 */
	private static KeptValue decryptKeptText(String encryptedText, Blob key)
	{
		if(!isWellFormedEncryptedText(encryptedText))
		{
			return null;
		}
		KeptValue keptValue = parseKeptText(UTIL_Crypto.decryptWithIntegrity(key, encryptedText));
		if(keptValue == null || keptValue.firstMoment > Datetime.now().addMinutes(FIRST_MOMENT_CLOCK_TOLERANCE_MINUTES))
		{
			return null;
		}
		return keptValue;
	}

	/**
	 * @description Writes a kept value as the kept text: JSON, through DTO_KeptText, without spaces or line ends.
	 *
	 * @param keptValue The kept value.
	 *
	 * @return The kept text.
	 */
	private static String buildKeptText(KeptValue keptValue)
	{
		DTO_KeptText keptText = new DTO_KeptText();
		keptText.owner = keptValue.ownerName;
		keptText.triggeringRecord = keptValue.triggeringRecordValue;
		keptText.realText = keptValue.realText;
		keptText.maskedTextHash = keptValue.maskedTextHash;
		keptText.firstMoment = keptValue.firstMoment;
		return JSON.serialize(keptText);
	}

	/**
	 * @description Reads a kept text back into a kept value, through DTO_KeptText. A part of the wrong kind makes the
	 * read of the JSON fail; openKeptValue turns that failure into UNREADABLE.
	 *
	 * @param keptText The kept text, opened.
	 *
	 * @return The kept value it describes, or null when it has no first moment, no real text or no masked-text hash.
	 */
	private static KeptValue parseKeptText(String keptText)
	{
		DTO_KeptText parts = (DTO_KeptText)new DTO_KeptText().deserialize(keptText);
		if(parts.firstMoment == null || parts.realText == null || parts.maskedTextHash == null)
		{
			return null;
		}
		return new KeptValue(parts.owner, parts.triggeringRecord, parts.realText, parts.maskedTextHash, parts.firstMoment);
	}

	/**
	 * @description Says whether an opened kept value belongs to the record in hand: its owner is the record's service
	 * name or chain name, its triggering record value is the record's (blank compared as blank), and its masked-text
	 * hash is the hash of the working field's text. A record of an object that has no owner field, or whose owner name
	 * is blank, never matches.
	 *
	 * @param keptValue The kept value read from the encrypted text.
	 * @param record The record it is opened for.
	 * @param workingField The field whose text the masked-text hash is checked against.
	 *
	 * @return True when every part matches.
	 */
	private static Boolean isKeptValueOfRecord(KeptValue keptValue, SObject record, SObjectField workingField)
	{
		String recordOwnerName = readTextField(record, OWNER_FIELDS_BY_OBJECT.get(record.getSObjectType()));
		String recordTriggeringValue = readTextField(record, TRIGGERING_RECORD_FIELDS_BY_OBJECT.get(record.getSObjectType()));
		return String.isNotBlank(recordOwnerName)
				&& recordOwnerName.equals(keptValue.ownerName)
				&& toBlankAsEmpty(recordTriggeringValue).equals(toBlankAsEmpty(keptValue.triggeringRecordValue))
				&& buildMaskedTextHash((String)record.get(workingField)).equals(keptValue.maskedTextHash);
	}

	/**
	 * @description Reads the text of one field of a record.
	 *
	 * @param record The record.
	 * @param field The field, or null when the record's object has no such field.
	 *
	 * @return The field's text, or null when there is no field.
	 */
	private static String readTextField(SObject record, SObjectField field)
	{
		return field == null ? null : (String)record.get(field);
	}

	/**
	 * @description Turns a blank text into the empty text, so two blank texts compare as equal.
	 *
	 * @param text The text.
	 *
	 * @return The empty text when the text is blank; the text otherwise.
	 */
	private static String toBlankAsEmpty(String text)
	{
		return String.isBlank(text) ? UTIL_String.EMPTY : text;
	}

	/**
	 * @description Says whether an encrypted text has the shape that encryptKeptValue writes: exactly three parts with
	 * two separators, no part empty, and each part written in Base64 exactly as Base64 writes its bytes.
	 *
	 * @param encryptedText The encrypted text.
	 *
	 * @return True when the text has that shape.
	 */
	private static Boolean isWellFormedEncryptedText(String encryptedText)
	{
		List<String> parts = encryptedText?.split(PART_SEPARATOR, KEEP_EVERY_PART);
		if(parts?.size() != PART_COUNT)
		{
			return false;
		}
		for(String part : parts)
		{
			if(String.isEmpty(part) || !EncodingUtil.base64Encode(EncodingUtil.base64Decode(part)).equals(part))
			{
				return false;
			}
		}
		return true;
	}

	/**
	 * @description Returns the key kept in memory, or reads the key row. When this transaction has not tried to insert
	 * a key, what the read found is kept in memory: the key, or the answer that the org has no key row. So the next call
	 * needs no query.
	 *
	 * @return What the read found: the key, and whether the org has no key row.
	 */
	private static KeyReading findKey()
	{
		KeyReading reading = new KeyReading();
		if(heldKey != null)
		{
			reading.key = heldKey;
			return reading;
		}
		if(hasFoundNoKeyRow)
		{
			reading.isRowMissing = true;
			return reading;
		}

		reading = readKeyFromRow();
		if(!hasTriedToInsertKey)
		{
			heldKey = reading.key;
			hasFoundNoKeyRow = reading.isRowMissing;
		}
		return reading;
	}

	/**
	 * @description Reads the org-level key row and decodes its key. Any failure is logged as a warning and answered as
	 * no key. Only a read that worked and found no row says the row is missing.
	 *
	 * @return What the read found: the key or null, and whether the org has no key row.
	 */
	private static KeyReading readKeyFromRow()
	{
		KeyReading reading = new KeyReading();
		try
		{
			EncryptionKey__c keyRow = queryOrganizationKeyRow();
			reading.isRowMissing = keyRow == null;
			reading.key = decodeKey(keyRow);
		}
		catch(Exception error)
		{
			logKeyNotAvailable(error);
		}
		return reading;
	}

	/**
	 * @description Reads the org-level row of EncryptionKey__c: the row whose SetupOwnerId is the org's Id. A row that
	 * belongs to a profile or a user is never returned.
	 *
	 * The read runs in system mode (field and object permissions are not checked) and ignores record sharing, because no
	 * user is given access to the setting. It is a query, never EncryptionKey__c.getOrgDefaults(), and it never uses the
	 * query cache: the platform's copy of the setting and a cached answer can both outlive a rollback.
	 *
	 * @return The org-level row, or null when the org has no key row.
	 */
	private static EncryptionKey__c queryOrganizationKeyRow()
	{
		return (EncryptionKey__c)QRY_Builder.selectFrom(EncryptionKey__c.SObjectType)
				.systemModeInternal()
				.bypassSharingInternal()
				.withoutCache()
				.fields(new List<SObjectField> {EncryptionKey__c.EncodedKey__c, EncryptionKey__c.SetupOwnerId})
				.condition(EncryptionKey__c.SetupOwnerId).equals(UserInfo.getOrganizationId())
				.getFirst();
	}

	/**
	 * @description Inserts the org-level key row with a new random key, then reads the row again by a query. The
	 * insert runs in system mode and allows a partial save, so a refused insert, such as a duplicate or a row lock,
	 * does not throw, and the row that is there is read. An exception from the insert or the read is logged and
	 * answered as null.
	 *
	 * @return The key the row holds after the insert, or null.
	 */
	private static Blob insertKeyRowAndReadItBack()
	{
		hasFoundNoKeyRow = false;
		try
		{
			EncryptionKey__c keyRow = new EncryptionKey__c
					(
							SetupOwnerId = UserInfo.getOrganizationId(),
							EncodedKey__c = EncodingUtil.base64Encode(UTIL_Crypto.generateEncryptionKey())
					);
			DML_Builder.newTransaction()
					.systemModeInternal()
					.bypassSharingInternal()
					.doInsert(keyRow)
					.allowPartial()
					.expectRefusal(StatusCode.DUPLICATE_VALUE)
					.expectRefusal(StatusCode.UNABLE_TO_LOCK_ROW)
					.execute();
			return decodeKey(queryOrganizationKeyRow());
		}
		catch(Exception error)
		{
			logKeyNotAvailable(error);
			return null;
		}
	}

	/**
	 * @description Decodes the key text of a row. A row whose text is blank, or is not Base64 of 32 bytes, gives null
	 * and logs a warning without the text. A text that is not Base64 at all makes the decode throw. The caller logs that
	 * and answers null.
	 *
	 * @param keyRow The org-level key row, or null when the org has none.
	 *
	 * @return The 256-bit key, or null.
	 */
	private static Blob decodeKey(EncryptionKey__c keyRow)
	{
		if(keyRow == null)
		{
			return null;
		}

		Blob key = String.isBlank(keyRow.EncodedKey__c) ? null : EncodingUtil.base64Decode(keyRow.EncodedKey__c);
		if(key?.size() != KEY_LENGTH_IN_BYTES)
		{
			LOG_Builder.build().warn(WARNING_KEY_UNREADABLE).emitAt(LOG_LOCATION);
			return null;
		}
		return key;
	}

	/**
	 * @description Logs a warning that the key could not be read or made. Only the error type is logged.
	 *
	 * @param error The error that stopped the read or the insert.
	 */
	private static void logKeyNotAvailable(Exception error)
	{
		LOG_Builder.build().warn(WARNING_KEY_NOT_AVAILABLE + error.getTypeName()).emitAt(LOG_LOCATION);
	}

	/**
	 * @description What is kept for one field of one record: its whole real text, what the value belongs to, the hash of
	 * the masked text that stands in the field, and when it was first kept.
	 */
	public inherited sharing class KeptValue
	{
		/**
		 * @description The owner of the record: the service name of an API call or an API issue, the chain name of a
		 * chain run.
		 */
		public String ownerName {get; private set;}

		/**
		 * @description The triggering record value of an API call or an API issue (its TriggeringRecordId__c): the
		 * business record the work is for. Blank for a chain run.
		 */
		public String triggeringRecordValue {get; private set;}

		/**
		 * @description The field's whole real text.
		 */
		public String realText {get; private set;}

		/**
		 * @description The SHA-256 hash of the field's masked text, from buildMaskedTextHash.
		 */
		public String maskedTextHash {get; private set;}

		/**
		 * @description When the value was first kept. The days a value can be used are counted from this moment, and no
		 * later save moves it.
		 */
		public Datetime firstMoment {get; private set;}

		/**
		 * @description Builds a kept value for a record. The owner and the triggering record value are read from the
		 * record.
		 *
		 * @param record The API call, API issue or chain run the value is kept for, with its owner field and its
		 * triggering record field loaded.
		 * @param realText The field's whole real text.
		 * @param maskedText The field's text after masking.
		 * @param firstMoment When the value was first kept.
		 *
		 * @example
		 * ```apex
		 * SVC_EncryptedValue.KeptValue keptValue = new SVC_EncryptedValue.KeptValue(apiCall, realText, apiCall.RequestParameters__c, Datetime.now());
		 * ```
		 */
		public KeptValue(SObject record, String realText, String maskedText, Datetime firstMoment)
		{
			this(readTextField(record, OWNER_FIELDS_BY_OBJECT.get(record.getSObjectType())),
					readTextField(record, TRIGGERING_RECORD_FIELDS_BY_OBJECT.get(record.getSObjectType())), realText, buildMaskedTextHash(maskedText),
					firstMoment);
		}

		/**
		 * @description Builds a kept value from the parts read back from a kept text.
		 *
		 * @param ownerName The owner's name.
		 * @param triggeringRecordValue The triggering record value.
		 * @param realText The real text.
		 * @param maskedTextHash The hash of the masked text.
		 * @param firstMoment When the value was first kept.
		 */
		private KeptValue(String ownerName, String triggeringRecordValue, String realText, String maskedTextHash, Datetime firstMoment)
		{
			this.ownerName = ownerName;
			this.triggeringRecordValue = triggeringRecordValue;
			this.realText = realText;
			this.maskedTextHash = maskedTextHash;
			this.firstMoment = firstMoment;
		}

		/**
		 * @description Describes this kept value without its real text: the owner, the triggering record value, the
		 * masked-text hash and the first moment. A log line or an error message that shows the value shows only this.
		 *
		 * @return The description.
		 *
		 * @example
		 * ```apex
		 * String description = String.valueOf(keptValue);
		 * ```
		 */
		public override String toString()
		{
			return 'KeptValue:[ownerName=' + ownerName + ', triggeringRecordValue=' + triggeringRecordValue + ', maskedTextHash=' + maskedTextHash
					+ ', firstMoment=' + firstMoment + ']';
		}
	}

	/**
	 * @description What openKeptValue answers: the outcome, the kept value only when the outcome is OPENED, and the
	 * kind of error only when an error made the outcome UNREADABLE.
	 */
	public inherited sharing class OpeningResult
	{
		/**
		 * @description What came of the attempt to open.
		 */
		public OpeningOutcome outcome {get; private set;}

		/**
		 * @description The opened kept value when the outcome is OPENED; null otherwise.
		 */
		public KeptValue keptValue {get; private set;}

		/**
		 * @description The type name of the error (for example System.JSONException) when an error made the outcome
		 * UNREADABLE; null otherwise. The error's message is not kept, because it could hold part of a real text.
		 */
		public String failureTypeName {get; private set;}

		/**
		 * @description Builds the answer of one attempt to open.
		 *
		 * @param outcome What came of it.
		 * @param keptValue The opened kept value, or null.
		 * @param failureTypeName The type name of the error that made it UNREADABLE, or null.
		 */
		private OpeningResult(OpeningOutcome outcome, KeptValue keptValue, String failureTypeName)
		{
			this.outcome = outcome;
			this.keptValue = keptValue;
			this.failureTypeName = failureTypeName;
		}

		/**
		 * @description Describes this answer without any real text: the outcome, the type name of the error, and the
		 * kept value as its own description shows it.
		 *
		 * @return The description.
		 *
		 * @example
		 * ```apex
		 * String description = String.valueOf(result);
		 * ```
		 */
		public override String toString()
		{
			return 'OpeningResult:[outcome=' + outcome + ', failureTypeName=' + failureTypeName + ', keptValue=' + keptValue + ']';
		}
	}

	/**
	 * @description The shape of the kept text, as it is written in JSON before it is encrypted. Only buildKeptText and
	 * parseKeptText use it.
	 *
	 * It has no JsonAccess annotation of its own. Without one, only code in the same namespace may turn it to and from
	 * JSON, which suits a class that holds a real text.
	 */
	private inherited sharing class DTO_KeptText extends DTO_JsonBase
	{
		/**
		 * @description The owner: the service name of a call or an issue, the chain name of a run.
		 */
		public String owner;

		/**
		 * @description The triggering record value of a call or an issue; blank for a run.
		 */
		public String triggeringRecord;

		/**
		 * @description The field's whole real text.
		 */
		public String realText;

		/**
		 * @description The SHA-256 hash of the field's masked text, from buildMaskedTextHash.
		 */
		public String maskedTextHash;

		/**
		 * @description When the value was first kept, in UTC.
		 */
		public Datetime firstMoment;

		/**
		 * @description Gives the type JSON is read into, so this class needs to be neither global nor found by name.
		 *
		 * @return The type of this class.
		 */
		public override Type getObjectType()
		{
			return DTO_KeptText.class;
		}
	}

	/**
	 * @description The fields of one object whose real text is kept, and the statuses that end the work of its records.
	 */
	private inherited sharing class KeptValueFields
	{
		/**
		 * @description The field whose real text is kept: the request parameters of a call or an issue, the context of
		 * a run.
		 */
		private final SObjectField workingField;

		/**
		 * @description The field that holds the encrypted text of the working field.
		 */
		private final SObjectField encryptedField;

		/**
		 * @description The Reusable Data Protection field, which says Encrypted or Masked.
		 */
		private final SObjectField protectionField;

		/**
		 * @description The status field of the record's work.
		 */
		private final SObjectField statusField;

		/**
		 * @description The statuses that end the record's work. A record saved with one of them needs its kept value no
		 * longer.
		 */
		private final Set<String> endStatuses;

		/**
		 * @description Builds the fields of one object.
		 *
		 * @param workingField The field whose real text is kept.
		 * @param encryptedField The field that holds its encrypted text.
		 * @param protectionField The Reusable Data Protection field.
		 * @param statusField The status field.
		 * @param endStatuses The statuses that end the record's work.
		 */
		@SuppressWarnings('PMD.ExcessiveParameterList')
		private KeptValueFields(SObjectField workingField, SObjectField encryptedField, SObjectField protectionField, SObjectField statusField, Set<String> endStatuses)
		{
			this.workingField = workingField;
			this.encryptedField = encryptedField;
			this.protectionField = protectionField;
			this.statusField = statusField;
			this.endStatuses = endStatuses;
		}

		/**
		 * @description Says whether a record's work ends with the status it is saved with.
		 *
		 * @param record The record being saved.
		 *
		 * @return True when its status is one that ends its work.
		 */
		private Boolean isAtItsEnd(SObject record)
		{
			return endStatuses.contains((String)record.get(statusField));
		}
	}

	/**
	 * @description What one read of the key found. A failed read, and a row that holds no usable key, both give no key
	 * and say the row is not missing, so no new key is made for them.
	 */
	private inherited sharing class KeyReading
	{
		/**
		 * @description The 256-bit key, or null when the read found no usable key.
		 */
		private Blob key;

		/**
		 * @description True only when the read worked and the org has no key row.
		 */
		private Boolean isRowMissing = false;
	}
}
