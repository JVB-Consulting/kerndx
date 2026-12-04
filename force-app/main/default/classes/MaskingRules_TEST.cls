// SPDX-License-Identifier: Apache-2.0
/**
 * @description Unit tests for the ready-made masking rules (`MaskingRule__mdt` records) the package ships. The class
 * keeps a copy of the values each shipped rule has in its record file. Every behaviour test runs the copy of a rule on
 * a sample text and checks the masked result. An admin may change a shipped rule in their org, so no test here checks
 * a value of the org's own records. The script `scripts/check-masking-shipped-values.js` compares each copy with its
 * record file, and checks the choices the package ships for its rules and targets. It runs with the script tests
 * (`npm run test:scripts`). In the org, the class checks only what holds whatever an admin changed: each shipped
 * rule is installed, the four targets of the older card rule are installed, and the newer card rule replaces the older
 * one exactly while the newer rule is on and both still mask the way they were shipped. Other test classes build a
 * copy of a shipped rule with `buildShippedRuleCopy`.
 *
 * @see UTIL_FrameworkMasker
 * @see UTIL_String
 * @see SEL_MaskingRule
 * @see SEL_MaskingTarget
 *
 * @author Jason van Beukering
 *
 * @group Data Masking
 *
 * @date April 2026, November 2026
 */
@IsTest(seeAllData=false isParallel=true)
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs,PMD.CognitiveComplexity,PMD.CyclomaticComplexity')
public class MaskingRules_TEST
{
	/**
	 * @description A replacement text an admin might put on a shipped rule in place of the shipped one. A changed
	 * replacement on the older card rule must stop the newer rule from replacing the older one.
	 */
	private static final String REPLACEMENT_CHANGED_BY_AN_ADMIN = '[CARD_HIDDEN_BY_ADMIN]';

	/**
	 * @description A pattern an admin might put on a shipped rule in place of the shipped one. It matches none of the
	 * sample texts in this class.
	 */
	private static final String PATTERN_CHANGED_BY_AN_ADMIN = 'PATTERN_CHANGED_BY_AN_ADMIN';

	/**
	 * @description The names of the four shipped targets that point at the older card rule, MaskCreditCard: one each
	 * for API calls, API issues, chain runs and log events.
	 */
	private static final List<String> OLDER_CARD_RULE_TARGET_NAMES = new List<String> {'ApiCall_All_Card', 'Issue_All_Card', 'Chain_All_Card', 'Event_All_Card'};

	/**
	 * @description A sample text with an email address, for MaskEmail.
	 */
	private static final String EMAIL_SAMPLE = 'contact alice@example.com today';

	/**
	 * @description The text MaskEmail makes of the email sample.
	 */
	private static final String EMAIL_SAMPLE_MASKED = 'contact redacted@example.com today';

	/**
	 * @description A sample text with a social security number written with hyphens, for MaskSsn.
	 */
	private static final String SSN_SAMPLE = 'SSN is 123-45-6789 verified';

	/**
	 * @description The text MaskSsn makes of the social security number sample.
	 */
	private static final String SSN_SAMPLE_MASKED = 'SSN is XXX-XX-XXXX verified';

	/**
	 * @description A sample text with a US phone number written with hyphens, for MaskPhoneUS.
	 */
	private static final String PHONE_US_SAMPLE = 'call 555-123-4567 now';

	/**
	 * @description The text MaskPhoneUS makes of the phone number sample.
	 */
	private static final String PHONE_US_SAMPLE_MASKED = 'call [PHONE_REDACTED] now';

	/**
	 * @description A sample text with a 16-digit card number written with hyphens, for the older card rule, MaskCreditCard.
	 */
	private static final String CREDIT_CARD_SAMPLE = 'card 4111-1111-1111-1111 saved';

	/**
	 * @description The text MaskCreditCard makes of the card number sample.
	 */
	private static final String CREDIT_CARD_SAMPLE_MASKED = 'card [CARD_REDACTED] saved';

	/**
	 * @description A sample text with a 16-digit Mastercard number from the 2-series, for the newer card rule, MaskPaymentCard.
	 */
	private static final String PAYMENT_CARD_SAMPLE = 'card 2223000048400011 saved';

	/**
	 * @description The text MaskPaymentCard makes of a sample with one card number between the words "card" and "saved".
	 */
	private static final String PAYMENT_CARD_SAMPLE_MASKED = 'card [CARD_REDACTED] saved';

	/**
	 * @description A sample text with a three-part token that starts with eyJ, for MaskJwt.
	 */
	private static final String JWT_SAMPLE = 'token eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjMifQ.abcdef here';

	/**
	 * @description The text MaskJwt makes of the token sample.
	 */
	private static final String JWT_SAMPLE_MASKED = 'token [JWT_REDACTED] here';

	/**
	 * @description A sample authorization header with a Bearer token, for MaskAuthHeader.
	 */
	private static final String AUTH_HEADER_SAMPLE = 'Authorization: Bearer s3cret';

	/**
	 * @description The text MaskAuthHeader makes of an authorization header sample.
	 */
	private static final String AUTH_HEADER_SAMPLE_MASKED = 'Authorization: [REDACTED]';

	/**
	 * @description A sample text with an 11-character SWIFT/BIC bank code, for MaskSwiftBic.
	 */
	private static final String SWIFT_BIC_SAMPLE = 'BIC DEUTDEFF500 verified';

	/**
	 * @description The text MaskSwiftBic makes of the bank code sample.
	 */
	private static final String SWIFT_BIC_SAMPLE_MASKED = 'BIC [BIC_REDACTED] verified';

	/**
	 * @description A sample text with a German IBAN account number, for MaskIban.
	 */
	private static final String IBAN_SAMPLE = 'IBAN DE89370400440532013000 present';

	/**
	 * @description The text MaskIban makes of the account number sample.
	 */
	private static final String IBAN_SAMPLE_MASKED = 'IBAN [IBAN_REDACTED] present';

	/**
	 * @description A sample text with a Medicare Beneficiary Identifier, for MaskMedicareBeneficiaryId.
	 */
	private static final String MEDICARE_BENEFICIARY_ID_SAMPLE = 'MBI 1EG4TE5MK73 on file';

	/**
	 * @description The text MaskMedicareBeneficiaryId makes of the identifier sample.
	 */
	private static final String MEDICARE_BENEFICIARY_ID_SAMPLE_MASKED = 'MBI [MBI_REDACTED] on file';

	/**
	 * @description A sample text with an AWS access key that starts with AKIA, for MaskAwsAccessKey.
	 */
	private static final String AWS_ACCESS_KEY_SAMPLE = 'AWS AKIAIOSFODNN7EXAMPLE used';

	/**
	 * @description The text MaskAwsAccessKey makes of the access key sample.
	 */
	private static final String AWS_ACCESS_KEY_SAMPLE_MASKED = 'AWS [AWS_KEY_REDACTED] used';

	/**
	 * @description A sample text with a web address that holds a user name and password, for MaskUrlBasicAuth.
	 */
	private static final String URL_BASIC_AUTH_SAMPLE = 'see https://admin:hunter2@example.com ok';

	/**
	 * @description The text MaskUrlBasicAuth makes of the web address sample.
	 */
	private static final String URL_BASIC_AUTH_SAMPLE_MASKED = 'see https://[USER]:[PWD]@example.com ok';

	/**
	 * @description A sample text with a private 192.168 network address, for MaskIpv4Private.
	 */
	private static final String IPV4_PRIVATE_SAMPLE = 'Connected to 192.168.1.1 ok';

	/**
	 * @description The text MaskIpv4Private makes of the network address sample.
	 */
	private static final String IPV4_PRIVATE_SAMPLE_MASKED = 'Connected to [IP_REDACTED] ok';

	/**
	 * @description A sample JSON text with a user name and a password, for MaskSecretKeys.
	 */
	private static final String SECRET_KEYS_SAMPLE = '{"user":"alice","password":"hunter2"}';

	/**
	 * @description The text the shipped MaskSecretKeys rule puts in place of the value of a secret key.
	 */
	private static final String SECRET_KEYS_REPLACEMENT = '***SECRET***';

	/**
	 * @description A sample JSON text with a patient id and a note, for MaskHealthKeywords.
	 */
	private static final String HEALTH_KEYWORDS_SAMPLE = '{"patient_id":"12345","note":"ok"}';

	/**
	 * @description The text the shipped MaskHealthKeywords rule puts in place of the value of a health key.
	 */
	private static final String HEALTH_KEYWORDS_REPLACEMENT = '***PHI***';

	/**
	 * @description A sample text with a 13-digit Visa card number, the shortest card the newer card rule masks.
	 */
	private static final String PAYMENT_CARD_THIRTEEN_DIGIT_SAMPLE = 'card 4222222222222 saved';

	/**
	 * @description The parameters of a saved API call: a time in milliseconds that passes the Luhn check, and the 13-digit
	 * Visa test number.
	 */
	private static final String PARAMETERS_WITH_A_TIMESTAMP_AND_A_CARD = '{"stamp":"1795087137000","card":"4222222222222"}';

	/**
	 * @description The same parameters after the copy of MaskPaymentCard has run: the time stays and the card is hidden.
	 */
	private static final String PARAMETERS_WITH_THE_CARD_HIDDEN = '{"stamp":"1795087137000","card":"[CARD_REDACTED]"}';

	/**
	 * @description The service name written on the API call the save test saves.
	 */
	private static final String SAVED_CALL_SERVICE_NAME = MaskingRules_TEST.class.getName();

	/**
	 * @description The values each shipped masking rule has in its record file, keyed by the rule's name: every field
	 * except the category and the description. The script `scripts/check-masking-shipped-values.js` fails when a value
	 * here differs from the record file, or when a shipped rule has no entry here. So a change to a shipped rule changes
	 * this table in the same commit, and a new shipped rule gets a new entry. Each field sits on its own line; a text too
	 * long for one line is split into pieces joined with a plus sign.
	 */
	private static final Map<String, Map<SObjectField, Object>> SHIPPED_RULE_VALUES_BY_NAME = new Map<String, Map<SObjectField, Object>>
	{
			SEL_MaskingRule.RULE_MASK_ADDRESS => new Map<SObjectField, Object>
			{
					MaskingRule__mdt.Mode__c => SEL_MaskingRule.MODE_REGEX,
					MaskingRule__mdt.Pattern__c => '(?s).+',
					MaskingRule__mdt.Replacement__c => '[ADDRESS_REDACTED]',
					MaskingRule__mdt.CaseSensitive__c => false,
					MaskingRule__mdt.MinInputLength__c => null,
					MaskingRule__mdt.ApplicableFieldTypes__c => null,
					MaskingRule__mdt.Order__c => 500.0,
					MaskingRule__mdt.IsActive__c => false,
					MaskingRule__mdt.FailureAction__c => SEL_MaskingRule.FAILURE_WRITE_FAILURE_MARKER,
					MaskingRule__mdt.Replaces__c => null,
					MaskingRule__mdt.ReplacesFingerprint__c => null,
					MaskingRule__mdt.ShippedFingerprint__c => null
			},
			SEL_MaskingRule.RULE_MASK_AUTH_HEADER => new Map<SObjectField, Object>
			{
					MaskingRule__mdt.Mode__c => SEL_MaskingRule.MODE_REGEX,
					MaskingRule__mdt.Pattern__c => '(?i)(authorization)\\s*[:=]\\s*(?:bearer\\s+)?\\S+',
					MaskingRule__mdt.Replacement__c => '$1: [REDACTED]',
					MaskingRule__mdt.CaseSensitive__c => false,
					MaskingRule__mdt.MinInputLength__c => null,
					MaskingRule__mdt.ApplicableFieldTypes__c => null,
					MaskingRule__mdt.Order__c => 310.0,
					MaskingRule__mdt.IsActive__c => false,
					MaskingRule__mdt.FailureAction__c => SEL_MaskingRule.FAILURE_WRITE_FAILURE_MARKER,
					MaskingRule__mdt.Replaces__c => null,
					MaskingRule__mdt.ReplacesFingerprint__c => null,
					MaskingRule__mdt.ShippedFingerprint__c => null
			},
			SEL_MaskingRule.RULE_MASK_AWS_ACCESS_KEY => new Map<SObjectField, Object>
			{
					MaskingRule__mdt.Mode__c => SEL_MaskingRule.MODE_REGEX,
					MaskingRule__mdt.Pattern__c => '\\b(?:AKIA|ASIA)[0-9A-Z]{16}\\b',
					MaskingRule__mdt.Replacement__c => '[AWS_KEY_REDACTED]',
					MaskingRule__mdt.CaseSensitive__c => true,
					MaskingRule__mdt.MinInputLength__c => null,
					MaskingRule__mdt.ApplicableFieldTypes__c => null,
					MaskingRule__mdt.Order__c => 330.0,
					MaskingRule__mdt.IsActive__c => false,
					MaskingRule__mdt.FailureAction__c => SEL_MaskingRule.FAILURE_WRITE_FAILURE_MARKER,
					MaskingRule__mdt.Replaces__c => null,
					MaskingRule__mdt.ReplacesFingerprint__c => null,
					MaskingRule__mdt.ShippedFingerprint__c => null
			},
			SEL_MaskingRule.RULE_MASK_CREDIT_CARD => new Map<SObjectField, Object>
			{
					MaskingRule__mdt.Mode__c => SEL_MaskingRule.MODE_CREDIT_CARD,
					MaskingRule__mdt.Pattern__c => '\\b(?:4(?:[ -]?\\d){12,15}|(?:5[1-5]|2(?:2[2-9]|[3-6]\\d|7[01]|720))(?:[ -]?\\d){14}|3[47](?:[ -]?\\d){13}|(?:6011|65\\d{2}|'
							+ '64[4-9]\\d)(?:[ -]?\\d){12}|3(?:0[0-5]|[68]\\d)(?:[ -]?\\d){11}|(?:2131|1800|35\\d{3})(?:[ -]?\\d){11}|(?:62|88)(?:[ -]?\\d){13,17})\\b',
					MaskingRule__mdt.Replacement__c => '[CARD_REDACTED]',
					MaskingRule__mdt.CaseSensitive__c => false,
					MaskingRule__mdt.MinInputLength__c => 15.0,
					MaskingRule__mdt.ApplicableFieldTypes__c => 'STRING;TEXTAREA;ENCRYPTEDSTRING',
					MaskingRule__mdt.Order__c => 200.0,
					MaskingRule__mdt.IsActive__c => false,
					MaskingRule__mdt.FailureAction__c => SEL_MaskingRule.FAILURE_WRITE_FAILURE_MARKER,
					MaskingRule__mdt.Replaces__c => null,
					MaskingRule__mdt.ReplacesFingerprint__c => null,
					MaskingRule__mdt.ShippedFingerprint__c => null
			},
			SEL_MaskingRule.RULE_MASK_EMAIL => new Map<SObjectField, Object>
			{
					MaskingRule__mdt.Mode__c => SEL_MaskingRule.MODE_REGEX,
					MaskingRule__mdt.Pattern__c => '\\b[A-Z0-9._%+-]+@([A-Z0-9.-]+\\.[A-Z]{2,})\\b',
					MaskingRule__mdt.Replacement__c => 'redacted@$1',
					MaskingRule__mdt.CaseSensitive__c => false,
					MaskingRule__mdt.MinInputLength__c => null,
					MaskingRule__mdt.ApplicableFieldTypes__c => null,
					MaskingRule__mdt.Order__c => 100.0,
					MaskingRule__mdt.IsActive__c => false,
					MaskingRule__mdt.FailureAction__c => SEL_MaskingRule.FAILURE_WRITE_FAILURE_MARKER,
					MaskingRule__mdt.Replaces__c => null,
					MaskingRule__mdt.ReplacesFingerprint__c => null,
					MaskingRule__mdt.ShippedFingerprint__c => null
			},
			SEL_MaskingRule.RULE_MASK_FREE_TEXT => new Map<SObjectField, Object>
			{
					MaskingRule__mdt.Mode__c => SEL_MaskingRule.MODE_REGEX,
					MaskingRule__mdt.Pattern__c => '(?s).+',
					MaskingRule__mdt.Replacement__c => '[TEXT_REDACTED]',
					MaskingRule__mdt.CaseSensitive__c => false,
					MaskingRule__mdt.MinInputLength__c => null,
					MaskingRule__mdt.ApplicableFieldTypes__c => null,
					MaskingRule__mdt.Order__c => 520.0,
					MaskingRule__mdt.IsActive__c => false,
					MaskingRule__mdt.FailureAction__c => SEL_MaskingRule.FAILURE_WRITE_FAILURE_MARKER,
					MaskingRule__mdt.Replaces__c => null,
					MaskingRule__mdt.ReplacesFingerprint__c => null,
					MaskingRule__mdt.ShippedFingerprint__c => null
			},
			SEL_MaskingRule.RULE_MASK_HEALTH_KEYWORDS => new Map<SObjectField, Object>
			{
					MaskingRule__mdt.Mode__c => SEL_MaskingRule.MODE_JSON_KEY,
					MaskingRule__mdt.Pattern__c => '^(diagnosis|mrn|rx_number|prescription|icd10|ndc|patient_id)$',
					MaskingRule__mdt.Replacement__c => '***PHI***',
					MaskingRule__mdt.CaseSensitive__c => false,
					MaskingRule__mdt.MinInputLength__c => null,
					MaskingRule__mdt.ApplicableFieldTypes__c => 'STRING;TEXTAREA',
					MaskingRule__mdt.Order__c => 240.0,
					MaskingRule__mdt.IsActive__c => false,
					MaskingRule__mdt.FailureAction__c => SEL_MaskingRule.FAILURE_BLOCK_DML,
					MaskingRule__mdt.Replaces__c => null,
					MaskingRule__mdt.ReplacesFingerprint__c => null,
					MaskingRule__mdt.ShippedFingerprint__c => null
			},
			SEL_MaskingRule.RULE_MASK_IBAN => new Map<SObjectField, Object>
			{
					MaskingRule__mdt.Mode__c => SEL_MaskingRule.MODE_REGEX,
					MaskingRule__mdt.Pattern__c => '\\b[A-Z]{2}\\d{2}[A-Z0-9]{4}\\d{7}[A-Z0-9]{0,16}\\b',
					MaskingRule__mdt.Replacement__c => '[IBAN_REDACTED]',
					MaskingRule__mdt.CaseSensitive__c => true,
					MaskingRule__mdt.MinInputLength__c => null,
					MaskingRule__mdt.ApplicableFieldTypes__c => null,
					MaskingRule__mdt.Order__c => 220.0,
					MaskingRule__mdt.IsActive__c => false,
					MaskingRule__mdt.FailureAction__c => SEL_MaskingRule.FAILURE_BLOCK_DML,
					MaskingRule__mdt.Replaces__c => null,
					MaskingRule__mdt.ReplacesFingerprint__c => null,
					MaskingRule__mdt.ShippedFingerprint__c => null
			},
			SEL_MaskingRule.RULE_MASK_IPV4_PRIVATE => new Map<SObjectField, Object>
			{
					MaskingRule__mdt.Mode__c => SEL_MaskingRule.MODE_REGEX,
					MaskingRule__mdt.Pattern__c => '\\b(?:10\\.\\d{1,3}\\.\\d{1,3}\\.\\d{1,3}|172\\.(?:1[6-9]|2\\d|3[01])\\.\\d{1,3}\\.\\d{1,3}|192\\.168\\.\\d{1,3}\\.\\d{1,3}|'
							+ '127\\.\\d{1,3}\\.\\d{1,3}\\.\\d{1,3})\\b',
					MaskingRule__mdt.Replacement__c => '[IP_REDACTED]',
					MaskingRule__mdt.CaseSensitive__c => false,
					MaskingRule__mdt.MinInputLength__c => null,
					MaskingRule__mdt.ApplicableFieldTypes__c => null,
					MaskingRule__mdt.Order__c => 400.0,
					MaskingRule__mdt.IsActive__c => false,
					MaskingRule__mdt.FailureAction__c => SEL_MaskingRule.FAILURE_WRITE_FAILURE_MARKER,
					MaskingRule__mdt.Replaces__c => null,
					MaskingRule__mdt.ReplacesFingerprint__c => null,
					MaskingRule__mdt.ShippedFingerprint__c => null
			},
			SEL_MaskingRule.RULE_MASK_JWT => new Map<SObjectField, Object>
			{
					MaskingRule__mdt.Mode__c => SEL_MaskingRule.MODE_REGEX,
					MaskingRule__mdt.Pattern__c => '(?<![A-Za-z0-9_-])eyJ[A-Za-z0-9_-]{2,4000}+\\.eyJ[A-Za-z0-9_-]{2,16000}+\\.[A-Za-z0-9_-]{1,2000}+(?![A-Za-z0-9_-])',
					MaskingRule__mdt.Replacement__c => '[JWT_REDACTED]',
					MaskingRule__mdt.CaseSensitive__c => true,
					MaskingRule__mdt.MinInputLength__c => 20.0,
					MaskingRule__mdt.ApplicableFieldTypes__c => null,
					MaskingRule__mdt.Order__c => 300.0,
					MaskingRule__mdt.IsActive__c => true,
					MaskingRule__mdt.FailureAction__c => SEL_MaskingRule.FAILURE_WRITE_FAILURE_MARKER,
					MaskingRule__mdt.Replaces__c => null,
					MaskingRule__mdt.ReplacesFingerprint__c => null,
					MaskingRule__mdt.ShippedFingerprint__c => null
			},
			SEL_MaskingRule.RULE_MASK_MEDICARE_BENEFICIARY_ID => new Map<SObjectField, Object>
			{
					MaskingRule__mdt.Mode__c => SEL_MaskingRule.MODE_REGEX,
					MaskingRule__mdt.Pattern__c => '\\b[1-9][ACDEFGHJKMNPQRTUVWXY][0-9ACDEFGHJKMNPQRTUVWXY]\\d[ACDEFGHJKMNPQRTUVWXY][0-9ACDEFGHJKMNPQRTUVWXY]\\d'
							+ '[ACDEFGHJKMNPQRTUVWXY][ACDEFGHJKMNPQRTUVWXY]\\d{2}\\b',
					MaskingRule__mdt.Replacement__c => '[MBI_REDACTED]',
					MaskingRule__mdt.CaseSensitive__c => true,
					MaskingRule__mdt.MinInputLength__c => null,
					MaskingRule__mdt.ApplicableFieldTypes__c => null,
					MaskingRule__mdt.Order__c => 230.0,
					MaskingRule__mdt.IsActive__c => false,
					MaskingRule__mdt.FailureAction__c => SEL_MaskingRule.FAILURE_BLOCK_DML,
					MaskingRule__mdt.Replaces__c => null,
					MaskingRule__mdt.ReplacesFingerprint__c => null,
					MaskingRule__mdt.ShippedFingerprint__c => null
			},
			SEL_MaskingRule.RULE_MASK_PAYMENT_CARD => new Map<SObjectField, Object>
			{
					MaskingRule__mdt.Mode__c => SEL_MaskingRule.MODE_CREDIT_CARD,
					MaskingRule__mdt.Pattern__c => '\\b\\d(?:[ -]?\\d){12,18}\\b',
					MaskingRule__mdt.Replacement__c => '[CARD_REDACTED]',
					MaskingRule__mdt.CaseSensitive__c => false,
					MaskingRule__mdt.MinInputLength__c => 13.0,
					MaskingRule__mdt.ApplicableFieldTypes__c => 'STRING;TEXTAREA;ENCRYPTEDSTRING',
					MaskingRule__mdt.Order__c => 200.0,
					MaskingRule__mdt.IsActive__c => true,
					MaskingRule__mdt.FailureAction__c => SEL_MaskingRule.FAILURE_WRITE_FAILURE_MARKER,
					MaskingRule__mdt.Replaces__c => SEL_MaskingRule.RULE_MASK_CREDIT_CARD,
					MaskingRule__mdt.ReplacesFingerprint__c => 'aeb3f2da3973c48bc65f18453bddb7091b7ed97a96667c913adbbb7b531c223e',
					MaskingRule__mdt.ShippedFingerprint__c => '1994186e53ad894797dbdf3e7e97bab1fa01c4aef1d85e6cf5dec32601c3fc35'
			},
			SEL_MaskingRule.RULE_MASK_PHONE_INTERNATIONAL => new Map<SObjectField, Object>
			{
					MaskingRule__mdt.Mode__c => SEL_MaskingRule.MODE_REGEX,
					MaskingRule__mdt.Pattern__c => '(?s).+',
					MaskingRule__mdt.Replacement__c => '[PHONE_REDACTED]',
					MaskingRule__mdt.CaseSensitive__c => false,
					MaskingRule__mdt.MinInputLength__c => null,
					MaskingRule__mdt.ApplicableFieldTypes__c => null,
					MaskingRule__mdt.Order__c => 530.0,
					MaskingRule__mdt.IsActive__c => false,
					MaskingRule__mdt.FailureAction__c => SEL_MaskingRule.FAILURE_WRITE_FAILURE_MARKER,
					MaskingRule__mdt.Replaces__c => null,
					MaskingRule__mdt.ReplacesFingerprint__c => null,
					MaskingRule__mdt.ShippedFingerprint__c => null
			},
			SEL_MaskingRule.RULE_MASK_PHONE_US => new Map<SObjectField, Object>
			{
					MaskingRule__mdt.Mode__c => SEL_MaskingRule.MODE_REGEX,
					MaskingRule__mdt.Pattern__c => '(?<!\\w)(?:\\+?1[-. ]?)?\\(?\\d{3}\\)?[-. ]?\\d{3}[-. ]?\\d{4}(?!\\w)',
					MaskingRule__mdt.Replacement__c => '[PHONE_REDACTED]',
					MaskingRule__mdt.CaseSensitive__c => false,
					MaskingRule__mdt.MinInputLength__c => null,
					MaskingRule__mdt.ApplicableFieldTypes__c => null,
					MaskingRule__mdt.Order__c => 120.0,
					MaskingRule__mdt.IsActive__c => false,
					MaskingRule__mdt.FailureAction__c => SEL_MaskingRule.FAILURE_WRITE_FAILURE_MARKER,
					MaskingRule__mdt.Replaces__c => null,
					MaskingRule__mdt.ReplacesFingerprint__c => null,
					MaskingRule__mdt.ShippedFingerprint__c => null
			},
			SEL_MaskingRule.RULE_MASK_SECRET_KEYS => new Map<SObjectField, Object>
			{
					MaskingRule__mdt.Mode__c => SEL_MaskingRule.MODE_JSON_KEY,
					MaskingRule__mdt.Pattern__c => '^(password|passwd|secret|token|api[_-]?key|authorization|bearer|client[_-]?secret|private[_-]?key|access[_-]?token|'
							+ 'refresh[_-]?token)$',
					MaskingRule__mdt.Replacement__c => '***SECRET***',
					MaskingRule__mdt.CaseSensitive__c => false,
					MaskingRule__mdt.MinInputLength__c => null,
					MaskingRule__mdt.ApplicableFieldTypes__c => 'STRING;TEXTAREA',
					MaskingRule__mdt.Order__c => 320.0,
					MaskingRule__mdt.IsActive__c => true,
					MaskingRule__mdt.FailureAction__c => SEL_MaskingRule.FAILURE_WRITE_FAILURE_MARKER,
					MaskingRule__mdt.Replaces__c => null,
					MaskingRule__mdt.ReplacesFingerprint__c => null,
					MaskingRule__mdt.ShippedFingerprint__c => null
			},
			SEL_MaskingRule.RULE_MASK_SSN => new Map<SObjectField, Object>
			{
					MaskingRule__mdt.Mode__c => SEL_MaskingRule.MODE_REGEX,
					MaskingRule__mdt.Pattern__c => '\\b(?!000|666)[0-8]\\d{2}([- ]?)\\d{2}\\1\\d{4}\\b',
					MaskingRule__mdt.Replacement__c => 'XXX-XX-XXXX',
					MaskingRule__mdt.CaseSensitive__c => false,
					MaskingRule__mdt.MinInputLength__c => null,
					MaskingRule__mdt.ApplicableFieldTypes__c => null,
					MaskingRule__mdt.Order__c => 110.0,
					MaskingRule__mdt.IsActive__c => false,
					MaskingRule__mdt.FailureAction__c => SEL_MaskingRule.FAILURE_WRITE_FAILURE_MARKER,
					MaskingRule__mdt.Replaces__c => null,
					MaskingRule__mdt.ReplacesFingerprint__c => null,
					MaskingRule__mdt.ShippedFingerprint__c => null
			},
			SEL_MaskingRule.RULE_MASK_SWIFT_BIC => new Map<SObjectField, Object>
			{
					MaskingRule__mdt.Mode__c => SEL_MaskingRule.MODE_REGEX,
					MaskingRule__mdt.Pattern__c => '\\b[A-Z]{4}[A-Z]{2}[A-Z0-9]{2}(?:[A-Z0-9]{3})?\\b',
					MaskingRule__mdt.Replacement__c => '[BIC_REDACTED]',
					MaskingRule__mdt.CaseSensitive__c => true,
					MaskingRule__mdt.MinInputLength__c => null,
					MaskingRule__mdt.ApplicableFieldTypes__c => null,
					MaskingRule__mdt.Order__c => 210.0,
					MaskingRule__mdt.IsActive__c => false,
					MaskingRule__mdt.FailureAction__c => SEL_MaskingRule.FAILURE_BLOCK_DML,
					MaskingRule__mdt.Replaces__c => null,
					MaskingRule__mdt.ReplacesFingerprint__c => null,
					MaskingRule__mdt.ShippedFingerprint__c => null
			},
			SEL_MaskingRule.RULE_MASK_URL_BASIC_AUTH => new Map<SObjectField, Object>
			{
					MaskingRule__mdt.Mode__c => SEL_MaskingRule.MODE_REGEX,
					MaskingRule__mdt.Pattern__c => '(https?://)([^:@\\s]+):([^@\\s]+)@',
					MaskingRule__mdt.Replacement__c => '$1[USER]:[PWD]@',
					MaskingRule__mdt.CaseSensitive__c => false,
					MaskingRule__mdt.MinInputLength__c => null,
					MaskingRule__mdt.ApplicableFieldTypes__c => null,
					MaskingRule__mdt.Order__c => 340.0,
					MaskingRule__mdt.IsActive__c => false,
					MaskingRule__mdt.FailureAction__c => SEL_MaskingRule.FAILURE_WRITE_FAILURE_MARKER,
					MaskingRule__mdt.Replaces__c => null,
					MaskingRule__mdt.ReplacesFingerprint__c => null,
					MaskingRule__mdt.ShippedFingerprint__c => null
			}
	};

	/**
	 * @description Tests that MaskEmail redacts the local-part and preserves the domain so the
	 * result is still a syntactically valid email address.
	 */
	@IsTest
	private static void shouldMaskEmail()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_EMAIL, EMAIL_SAMPLE, EMAIL_SAMPLE_MASKED);
	}

	/**
	 * @description Tests that MaskSsn redacts nine-digit SSNs with hyphen separators.
	 */
	@IsTest
	private static void shouldMaskSsn()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_SSN, SSN_SAMPLE, SSN_SAMPLE_MASKED);
	}

	/**
	 * @description Tests that MaskSsn excludes invalid SSN prefix 000.
	 */
	@IsTest
	private static void shouldNotMaskInvalidSsnPrefix()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_SSN, 'ID 000-12-3456 passes', 'ID 000-12-3456 passes');
	}

	/**
	 * @description Tests that MaskPhoneUS redacts US-format phone numbers with dashes.
	 */
	@IsTest
	private static void shouldMaskPhoneUS()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_PHONE_US, PHONE_US_SAMPLE, PHONE_US_SAMPLE_MASKED);
	}

	/**
	 * @description Tests that the older card rule, MaskCreditCard, masks a 16-digit card number written with hyphens.
	 * The older rule still ships the values it shipped with in version 1.0.
	 */
	@IsTest
	private static void shouldMaskCreditCard()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_CREDIT_CARD, CREDIT_CARD_SAMPLE, CREDIT_CARD_SAMPLE_MASKED);
	}

	/**
	 * @description Tests the card checks on the shipped records the org has installed. Each of the four targets of the
	 * older card rule must be installed, because a subscriber cannot delete a record the package installed. The newer
	 * card rule must replace the older one exactly while the newer rule is on and both rules still mask the way they
	 * were shipped. Both checks hold whatever an admin changed on the card rules or their targets.
	 */
	@IsTest
	@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveAsserts')
	private static void shouldInstallTheOlderCardRuleTargetsAndReplaceTheOlderRule()
	{
		assertCardRulesHoldInAnyOrg();
	}

	/**
	 * @description Tests the card checks on card rules an admin changed after a fresh install: the newer rule is on, the
	 * older rule is off, and the admin moved the older rule to the Block DML failure action. The failure action plays no
	 * part in whether the newer rule replaces the older one, so the checks must pass.
	 */
	@IsTest
	private static void shouldPassTheCardChecksWhenAnAdminChangedTheOlderCardRuleFailureAction()
	{
		registerCardRules(
				buildCardRuleCopy(SEL_MaskingRule.RULE_MASK_PAYMENT_CARD, true, SEL_MaskingRule.FAILURE_WRITE_FAILURE_MARKER),
				buildCardRuleCopy(SEL_MaskingRule.RULE_MASK_CREDIT_CARD, false, SEL_MaskingRule.FAILURE_BLOCK_DML));

		Assert.isTrue(isOlderCardRuleReplaced(), 'Expected the newer card rule to replace the older one while the newer rule is on');
		assertCardRulesHoldInAnyOrg();
	}

	/**
	 * @description Tests the card checks on card rules that carry the values an org upgraded from an earlier version
	 * keeps: both rules on Block DML, and the older rule on. The newer rule must still replace the older one there, and
	 * the checks must pass.
	 */
	@IsTest
	private static void shouldCheckThatTheNewerCardRuleStillReplacesTheOlderOneAfterAnUpgrade()
	{
		registerCardRules(
				buildCardRuleCopy(SEL_MaskingRule.RULE_MASK_PAYMENT_CARD, true, SEL_MaskingRule.FAILURE_BLOCK_DML),
				buildCardRuleCopy(SEL_MaskingRule.RULE_MASK_CREDIT_CARD, true, SEL_MaskingRule.FAILURE_BLOCK_DML));

		Assert.isTrue(isOlderCardRuleReplaced(), 'Expected the newer card rule to replace the older one in the upgraded org');
		assertCardRulesHoldInAnyOrg();
	}

	/**
	 * @description Tests the card checks in an org whose admin changed the replacement text of the older card rule. The
	 * changed rule no longer matches the fingerprint stored on the newer rule (a short code worked out from the values
	 * that decide how a rule masks), so the newer rule must not replace the older one, and the older rule keeps masking.
	 */
	@IsTest
	private static void shouldStopReplacingTheOlderCardRuleWhenAnAdminChangedItsReplacement()
	{
		MaskingRule__mdt newer = buildCardRuleCopy(SEL_MaskingRule.RULE_MASK_PAYMENT_CARD, true, SEL_MaskingRule.FAILURE_BLOCK_DML);
		MaskingRule__mdt older = buildCardRuleCopy(SEL_MaskingRule.RULE_MASK_CREDIT_CARD, true, SEL_MaskingRule.FAILURE_BLOCK_DML);
		older.Replacement__c = REPLACEMENT_CHANGED_BY_AN_ADMIN;
		registerCardRules(newer, older);

		Assert.areNotEqual(newer.ReplacesFingerprint__c, SEL_MaskingRule.computeFingerprint(older),
				'Expected the changed older card rule to no longer match the fingerprint stored on the newer rule');
		Assert.isFalse(isOlderCardRuleReplaced(), 'Expected the newer card rule not to replace the older one after an admin changed its replacement');
		assertCardRulesHoldInAnyOrg();
	}

	/**
	 * @description Tests the card checks in an org whose admin switched the newer card rule off. A rule that is off
	 * replaces nothing, so the older rule keeps masking even though both rules still carry their shipped values.
	 */
	@IsTest
	private static void shouldKeepTheOlderCardRuleRunningWhenTheNewerOneIsOff()
	{
		registerCardRules(
				buildCardRuleCopy(SEL_MaskingRule.RULE_MASK_PAYMENT_CARD, false, SEL_MaskingRule.FAILURE_BLOCK_DML),
				buildCardRuleCopy(SEL_MaskingRule.RULE_MASK_CREDIT_CARD, true, SEL_MaskingRule.FAILURE_BLOCK_DML));

		Assert.isFalse(isOlderCardRuleReplaced(), 'Expected the newer card rule not to replace the older one while the newer rule is off');
		assertCardRulesHoldInAnyOrg();
	}

	/**
	 * @description Tests that the fingerprints stored on the copy of MaskPaymentCard are the ones the fingerprint code
	 * gives for the copies of the two card rules, read the way the masking engine reads them. The copies equal the record
	 * files (the script check proves that), so this test proves that the fingerprints the files ship are right. A wrong
	 * stored fingerprint reads as a rule an admin changed, and the newer rule would then never replace the older one.
	 */
	@IsTest
	private static void shouldShipAFingerprintThatMatchesTheHelperForEachCardRule()
	{
		registerEveryShippedRuleCopy();
		MaskingRule__mdt newer = findShippedRule(SEL_MaskingRule.RULE_MASK_PAYMENT_CARD);
		MaskingRule__mdt older = findShippedRule(SEL_MaskingRule.RULE_MASK_CREDIT_CARD);

		Assert.areEqual(SEL_MaskingRule.computeFingerprint(newer), newer.ShippedFingerprint__c,
				'Expected the stored fingerprint of ' + SEL_MaskingRule.RULE_MASK_PAYMENT_CARD + ' to match its values');
		Assert.areEqual(SEL_MaskingRule.computeFingerprint(older), newer.ReplacesFingerprint__c,
				'Expected the stored fingerprint of ' + SEL_MaskingRule.RULE_MASK_CREDIT_CARD + ' to match its values');
	}

	/**
	 * @description Tests that each shipped rule in the table of copies is installed in the org. A subscriber cannot
	 * delete a record the package installed, so this holds in every org. The script check makes sure the table names
	 * every shipped rule.
	 */
	@IsTest
	private static void shouldInstallEveryShippedRule()
	{
		for(String ruleName : SHIPPED_RULE_VALUES_BY_NAME.keySet())
		{
			Assert.areEqual(ruleName, findShippedRule(ruleName).DeveloperName, 'Expected the shipped rule ' + ruleName + ' to be installed');
		}
	}

	/**
	 * @description Tests that the masking tests still pass when an admin changed every shipped rule in the org: a new
	 * pattern and replacement, the other failure action, and the other on or off state. The changed rules stand in for
	 * the org's records, and one sample of each rule that has a test in this class must still give the text its test
	 * expects, because the tests run the copies of the shipped values.
	 */
	@IsTest
	private static void shouldMaskWithTheShippedValuesWhenAnAdminChangedEveryRule()
	{
		registerRules(buildCopiesChangedByAnAdmin());

		assertRuleMasks(SEL_MaskingRule.RULE_MASK_EMAIL, EMAIL_SAMPLE, EMAIL_SAMPLE_MASKED);
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_SSN, SSN_SAMPLE, SSN_SAMPLE_MASKED);
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_PHONE_US, PHONE_US_SAMPLE, PHONE_US_SAMPLE_MASKED);
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_CREDIT_CARD, CREDIT_CARD_SAMPLE, CREDIT_CARD_SAMPLE_MASKED);
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_PAYMENT_CARD, PAYMENT_CARD_SAMPLE, PAYMENT_CARD_SAMPLE_MASKED);
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_JWT, JWT_SAMPLE, JWT_SAMPLE_MASKED);
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_AUTH_HEADER, AUTH_HEADER_SAMPLE, AUTH_HEADER_SAMPLE_MASKED);
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_SWIFT_BIC, SWIFT_BIC_SAMPLE, SWIFT_BIC_SAMPLE_MASKED);
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_IBAN, IBAN_SAMPLE, IBAN_SAMPLE_MASKED);
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_MEDICARE_BENEFICIARY_ID, MEDICARE_BENEFICIARY_ID_SAMPLE, MEDICARE_BENEFICIARY_ID_SAMPLE_MASKED);
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_AWS_ACCESS_KEY, AWS_ACCESS_KEY_SAMPLE, AWS_ACCESS_KEY_SAMPLE_MASKED);
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_URL_BASIC_AUTH, URL_BASIC_AUTH_SAMPLE, URL_BASIC_AUTH_SAMPLE_MASKED);
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_IPV4_PRIVATE, IPV4_PRIVATE_SAMPLE, IPV4_PRIVATE_SAMPLE_MASKED);

		Map<String, Object> secretKeys = (Map<String, Object>)JSON.deserializeUntyped(applyRule(SEL_MaskingRule.RULE_MASK_SECRET_KEYS, SECRET_KEYS_SAMPLE));
		Assert.areEqual(SECRET_KEYS_REPLACEMENT, secretKeys.get('password'), 'Expected MaskSecretKeys to hide the password with its shipped replacement');

		Map<String, Object> healthKeys = (Map<String, Object>)JSON.deserializeUntyped(applyRule(SEL_MaskingRule.RULE_MASK_HEALTH_KEYWORDS, HEALTH_KEYWORDS_SAMPLE));
		Assert.areEqual(HEALTH_KEYWORDS_REPLACEMENT, healthKeys.get('patient_id'), 'Expected MaskHealthKeywords to hide the patient id with its shipped replacement');
	}

	/**
	 * @description Tests that MaskJwt redacts a three-segment token starting with the eyJ header.
	 */
	@IsTest
	private static void shouldMaskJwt()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_JWT, JWT_SAMPLE, JWT_SAMPLE_MASKED);
	}

	/**
	 * @description Tests that the MaskJwt pattern still matches a very short real token. The token
	 * has 32 characters, just over the 20 character floor. This test applies the pattern only and does
	 * not look at the floor. The script check checks the floor value itself.
	 */
	@IsTest
	private static void shouldMaskAMinimalJwtLongerThanTheLengthFloor()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_JWT, 'eyJhbGciOiJub25lIn0.eyJhIjoxfQ.x', '[JWT_REDACTED]');
	}

	/**
	 * @description Tests that MaskAuthHeader redacts the full value after "Authorization:"
	 * including an optional "Bearer " scheme prefix.
	 */
	@IsTest
	private static void shouldMaskAuthHeaderWithBearerScheme()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_AUTH_HEADER, AUTH_HEADER_SAMPLE, AUTH_HEADER_SAMPLE_MASKED);
	}

	/**
	 * @description Tests that MaskAuthHeader also redacts a raw token after Authorization:
	 * (no Bearer scheme prefix).
	 */
	@IsTest
	private static void shouldMaskAuthHeaderWithRawToken()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_AUTH_HEADER, 'Authorization: abc123xyz', AUTH_HEADER_SAMPLE_MASKED);
	}

	/**
	 * @description Tests that MaskSecretKeys (JsonKey mode) redacts the value under a password
	 * key in a JSON payload while leaving sibling keys intact.
	 */
	@IsTest
	private static void shouldMaskSecretKeysInJson()
	{
		String output = applyRule(SEL_MaskingRule.RULE_MASK_SECRET_KEYS, SECRET_KEYS_SAMPLE);

		Map<String, Object> parsed = (Map<String, Object>)JSON.deserializeUntyped(output);
		Assert.areEqual(SECRET_KEYS_REPLACEMENT, parsed.get('password'), 'Expected the password value to be redacted');
		Assert.areEqual('alice', parsed.get('user'), 'Expected the sibling key to remain');
	}

	/**
	 * @description Tests that MaskSecretKeys also redacts nested secret-key values.
	 */
	@IsTest
	private static void shouldMaskSecretKeysAtNestedDepth()
	{
		String input = '{"outer":{"api_key":"xyz","note":"ok"}}';
		String output = applyRule(SEL_MaskingRule.RULE_MASK_SECRET_KEYS, input);

		Map<String, Object> parsed = (Map<String, Object>)JSON.deserializeUntyped(output);
		Map<String, Object> innerMap = (Map<String, Object>)parsed.get('outer');
		Assert.areEqual(SECRET_KEYS_REPLACEMENT, innerMap.get('api_key'), 'Expected the nested api_key value to be redacted');
		Assert.areEqual('ok', innerMap.get('note'), 'Expected the nested non-secret key to remain');
	}

	/**
	 * @description Tests that MaskSwiftBic redacts an 11-character SWIFT/BIC code.
	 */
	@IsTest
	private static void shouldMaskSwiftBic()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_SWIFT_BIC, SWIFT_BIC_SAMPLE, SWIFT_BIC_SAMPLE_MASKED);
	}

	/**
	 * @description Tests that MaskIban redacts a valid IBAN format account number.
	 */
	@IsTest
	private static void shouldMaskIban()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_IBAN, IBAN_SAMPLE, IBAN_SAMPLE_MASKED);
	}

	/**
	 * @description Tests that MaskMedicareBeneficiaryId redacts an 11-character MBI that follows the
	 * CMS format, where each position allows certain characters.
	 */
	@IsTest
	private static void shouldMaskMedicareBeneficiaryId()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_MEDICARE_BENEFICIARY_ID, MEDICARE_BENEFICIARY_ID_SAMPLE, MEDICARE_BENEFICIARY_ID_SAMPLE_MASKED);
	}

	/**
	 * @description Tests that MaskHealthKeywords redacts a patient_id value in a JSON payload.
	 */
	@IsTest
	private static void shouldMaskHealthKeywords()
	{
		String output = applyRule(SEL_MaskingRule.RULE_MASK_HEALTH_KEYWORDS, HEALTH_KEYWORDS_SAMPLE);

		Map<String, Object> parsed = (Map<String, Object>)JSON.deserializeUntyped(output);
		Assert.areEqual(HEALTH_KEYWORDS_REPLACEMENT, parsed.get('patient_id'), 'Expected the patient_id value to be redacted');
		Assert.areEqual('ok', parsed.get('note'), 'Expected the non-PHI key to remain');
	}

	/**
	 * @description Tests that MaskAwsAccessKey redacts a 20-character AKIA-prefixed
	 * (AWS Access Key ID) permanent IAM key.
	 */
	@IsTest
	private static void shouldMaskAwsAccessKey()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_AWS_ACCESS_KEY, AWS_ACCESS_KEY_SAMPLE, AWS_ACCESS_KEY_SAMPLE_MASKED);
	}

	/**
	 * @description Tests that MaskUrlBasicAuth redacts embedded user:password in a URL while
	 * preserving the scheme and host.
	 */
	@IsTest
	private static void shouldMaskUrlBasicAuth()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_URL_BASIC_AUTH, URL_BASIC_AUTH_SAMPLE, URL_BASIC_AUTH_SAMPLE_MASKED);
	}

	/**
	 * @description Tests that MaskIpv4Private redacts a 192.168.x.x private-range address.
	 */
	@IsTest
	private static void shouldMaskIpv4Private()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_IPV4_PRIVATE, IPV4_PRIVATE_SAMPLE, IPV4_PRIVATE_SAMPLE_MASKED);
	}

	/**
	 * @description Tests that MaskSsn excludes the invalid 666 prefix (known never-issued).
	 */
	@IsTest
	private static void shouldNotMaskSsnWithPrefix666()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_SSN, 'record 666-12-3456 kept', 'record 666-12-3456 kept');
	}

	/**
	 * @description Tests that MaskMedicareBeneficiaryId rejects MBIs containing the
	 * excluded-letter set (S, L, O, I, B, Z). The 'S' in position 2 should prevent a match.
	 */
	@IsTest
	private static void shouldNotMaskMbiWithExcludedLetter()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_MEDICARE_BENEFICIARY_ID, 'MBI 1SG4TE5MK73 rejected', 'MBI 1SG4TE5MK73 rejected');
	}

	/**
	 * @description Tests that MaskSwiftBic is case-sensitive: lower-case text with the BIC shape
	 * must NOT be redacted (so the rule does not match normal lower-case words).
	 */
	@IsTest
	private static void shouldNotMaskLowercaseSwiftBic()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_SWIFT_BIC, 'not a bic deutdeff500 here', 'not a bic deutdeff500 here');
	}

	/**
	 * @description Tests that MaskAwsAccessKey is case-sensitive: lower-case akia text
	 * should NOT be redacted.
	 */
	@IsTest
	private static void shouldNotMaskLowercaseAwsAccessKey()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_AWS_ACCESS_KEY, 'value akiaiosfodnn7example stays', 'value akiaiosfodnn7example stays');
	}

	/**
	 * @description Tests that MaskIpv4Private does NOT redact public IPv4 addresses (only
	 * RFC1918 private ranges + 127.x loopback are in scope).
	 */
	@IsTest
	private static void shouldNotMaskPublicIpv4Address()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_IPV4_PRIVATE, 'public 8.8.8.8 kept', 'public 8.8.8.8 kept');
	}

	/**
	 * @description Tests that MaskSecretKeys recognises the hyphen-variant api-key spelling,
	 * not just the underscore form.
	 */
	@IsTest
	private static void shouldMaskSecretKeysHyphenVariant()
	{
		String input = '{"api-key":"xyz","note":"ok"}';
		String output = applyRule(SEL_MaskingRule.RULE_MASK_SECRET_KEYS, input);

		Map<String, Object> parsed = (Map<String, Object>)JSON.deserializeUntyped(output);
		Assert.areEqual(SECRET_KEYS_REPLACEMENT, parsed.get('api-key'), 'Expected the api-key value to be redacted');
	}

	/**
	 * @description Tests that MaskPhoneUS recognises the parenthesised format common in the US.
	 */
	@IsTest
	private static void shouldMaskPhoneWithParentheses()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_PHONE_US, 'call (555) 123-4567 now', 'call [PHONE_REDACTED] now');
	}

	/**
	 * @description Tests that MaskUrlBasicAuth preserves the scheme and host so log readers
	 * still see which endpoint was involved.
	 */
	@IsTest
	@SuppressWarnings('HttpUrlsUsage')
	private static void shouldPreserveSchemeAndHostInMaskUrlBasicAuth()
	{
		String output = applyRule(SEL_MaskingRule.RULE_MASK_URL_BASIC_AUTH, 'http://user:pwd@api.example.com/path');

		Assert.isTrue(output.contains('api.example.com'), 'Expected the host to be preserved');
		Assert.isFalse(output.contains('user:pwd'), 'Expected the credentials not to remain');
		Assert.isTrue(output.startsWith('http://[USER]:[PWD]@'), 'Expected the scheme and the redaction markers to appear first');
	}

	/**
	 * @description Tests that MaskEmail handles plus-addressed (alias) emails, a common
	 * subscriber pattern that shouldn't break pattern matching.
	 */
	@IsTest
	private static void shouldMaskPlusAddressedEmail()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_EMAIL, 'user alice+marketing@example.com signed up', 'user redacted@example.com signed up');
	}

	/**
	 * @description Tests that MaskEmail handles subdomains and two-level TLDs.
	 */
	@IsTest
	private static void shouldMaskSubdomainEmail()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_EMAIL, 'contact support@mail.example.co.uk today', 'contact redacted@mail.example.co.uk today');
	}

	/**
	 * @description Tests that MaskSsn handles space-separated format.
	 */
	@IsTest
	private static void shouldMaskSsnWithSpaceSeparators()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_SSN, 'ID 123 45 6789 filed', 'ID XXX-XX-XXXX filed');
	}

	/**
	 * @description Tests that MaskSsn handles no-separator format.
	 */
	@IsTest
	private static void shouldMaskSsnWithoutSeparators()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_SSN, 'packed 123456789 format', 'packed XXX-XX-XXXX format');
	}

	/**
	 * @description Tests that MaskPhoneUS handles dot-separated format.
	 */
	@IsTest
	private static void shouldMaskPhoneWithDotSeparators()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_PHONE_US, 'call 555.123.4567 asap', 'call [PHONE_REDACTED] asap');
	}

	/**
	 * @description Tests that MaskPhoneUS handles the +1 country code prefix.
	 */
	@IsTest
	private static void shouldMaskPhoneWithCountryCode()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_PHONE_US, 'dial +1 555-123-4567 now', 'dial [PHONE_REDACTED] now');
	}

	/**
	 * @description Tests that the older card rule, MaskCreditCard, masks a 15-digit Amex card. The older rule still
	 * ships the values it shipped with in version 1.0.
	 */
	@IsTest
	private static void shouldMaskCreditCard15DigitAmex()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_CREDIT_CARD, 'amex 378282246310005 saved', 'amex [CARD_REDACTED] saved');
	}

	/**
	 * @description Tests that Mask Payment Card Numbers does NOT redact a 13-digit millisecond
	 * timestamp. The digit-run pattern matches the 13-digit value, but the value starts with 1, and
	 * a 13-digit number that starts with 1 is not a card number, so the card check leaves it alone.
	 * This guards against a false match that a
	 * subscriber test (SubscriberChainSteps_TEST) hit when part of its correlation ID
	 * `correlation-1776297919466` was redacted.
	 */
	@IsTest
	private static void shouldNotMaskTimestampDigits()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_PAYMENT_CARD, 'correlation-1776297919466 saved', 'correlation-1776297919466 saved');
	}

	/**
	 * @description Tests that the older card rule, MaskCreditCard, masks 16 digits separated by spaces. The older rule
	 * still ships the values it shipped with in version 1.0.
	 */
	@IsTest
	private static void shouldMaskCreditCardWithSpaces()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_CREDIT_CARD, 'card 4111 1111 1111 1111 saved', 'card [CARD_REDACTED] saved');
	}

	/**
	 * @description Guards the 2-series Mastercard fix. Standard 16-digit Mastercard 2-series cards
	 * (BIN range 2221-2720, issued since 2017) must be masked. The older MaskCreditCard pattern, built
	 * from a list of issuers, never matched them; the successor's Luhn-checked digit-run pattern does.
	 */
	@IsTest
	private static void shouldMaskTwoSeriesMastercard()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_PAYMENT_CARD, PAYMENT_CARD_SAMPLE, PAYMENT_CARD_SAMPLE_MASKED);
	}

	/**
	 * @description Tests that Mask Payment Card Numbers redacts a 19-digit card (the longest
	 * supported length), here a UnionPay number, and a 13-digit Visa card (the shortest). The
	 * successor's Luhn-checked digit-run pattern accepts every length from 13 to 19 digits.
	 */
	@IsTest
	private static void shouldMaskTheShortestAndLongestCardLengths()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_PAYMENT_CARD, 'card 6205500000000000004 saved', PAYMENT_CARD_SAMPLE_MASKED);
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_PAYMENT_CARD, PAYMENT_CARD_THIRTEEN_DIGIT_SAMPLE, PAYMENT_CARD_SAMPLE_MASKED);
	}

	/**
	 * @description Tests that the masking engine skips the older card rule, MaskCreditCard, when it reads the copies of
	 * every shipped rule: the newer rule, Mask Payment Card Numbers, is on and both rules carry their shipped values, so
	 * the newer rule replaces the older one. The older record keeps the values it shipped with in version 1.0 on
	 * purpose, and must never be brought up to date: the fingerprint stored on the newer rule is worked out from those
	 * values, and the same values make new installs and upgraded orgs behave the same. The script check states the
	 * shipped values.
	 */
	@IsTest
	private static void shouldReplaceTheOlderCardRuleOnTheShippedCopies()
	{
		registerEveryShippedRuleCopy();
		List<MaskingRule__mdt> universe = new SEL_MaskingTarget().getAllRulesById().values();
		String predecessorKey = SEL_MaskingRule.resolveQualifiedDeveloperName(findShippedRule(SEL_MaskingRule.RULE_MASK_CREDIT_CARD));

		Assert.isTrue(SEL_MaskingRule.findSupersededRuleNames(universe).contains(predecessorKey),
				'Expected the newer card rule to replace the older one while both carry their shipped values and the newer rule is on');
	}

	/**
	 * @description Guards against a masking bug a user reported coming back. Runs the copy of the shipped
	 * Mask Payment Card Numbers rule (a broad digit-run regex checked with the Luhn mod-10 checksum, plus
	 * MinInputLength and ApplicableFieldTypes) through the full `UTIL_FrameworkMasker` path against a
	 * `LogEntryEvent__e` that carries a 16-digit transaction ID. The regex matches the digit run, but
	 * the value fails the Luhn checksum, so the engine keeps it. If a later change drops the Luhn check,
	 * this test fails. The org's own rules and targets are hidden, so an admin's set-up cannot change the result.
	 */
	@IsTest
	private static void shouldPreserveParentTransactionIdOnLogEntryEvent()
	{
		registerShippedPaymentCardRuleOn(LogEntryEvent__e.SObjectType, LogEntryEvent__e.ParentTransactionId__c);
		String originalValue = 'TID:1234567890123456';
		LogEntryEvent__e event = new LogEntryEvent__e(ParentTransactionId__c = originalValue);

		UTIL_FrameworkMasker.forRecord(event).apply();

		Assert.areEqual(originalValue, event.ParentTransactionId__c,
				'Expected the copy of MaskPaymentCard to keep a Luhn-invalid 16-digit transaction ID starting with 1 on LogEntryEvent__e');
	}

	/**
	 * @description Guards that a value shaped like a Salesforce Request ID is not changed by the copy of
	 * the shipped Mask Payment Card Numbers rule. Request IDs mix upper-case letters with digits, so there is never a run of 13
	 * or more digits in a row (the least the digit-run pattern needs): the regex never matches and the
	 * Luhn check is never reached. Guards against a later rule edit that loosens the regex so it
	 * matches mixes of letters and digits.
	 */
	@IsTest
	private static void shouldPreserveSalesforceRequestIdShapedTransactionIdOnLogEntryEvent()
	{
		registerShippedPaymentCardRuleOn(LogEntryEvent__e.SObjectType, LogEntryEvent__e.TransactionId__c);
		String requestId = '4Zc2aA00A00000001EEyAAM';
		LogEntryEvent__e event = new LogEntryEvent__e(TransactionId__c = requestId);

		UTIL_FrameworkMasker.forRecord(event).apply();

		Assert.areEqual(requestId, event.TransactionId__c, 'Expected the copy of MaskPaymentCard to keep a value shaped like a Salesforce Request ID on LogEntryEvent__e');
	}

	/**
	 * @description Guards a correlation ID shaped like a UUID. UUIDs are hex digits and hyphens: the
	 * hex letters `a-f` break every digit run into at most 8 characters (the first part of the UUID
	 * shape `8-4-4-4-12`). No part reaches the 13-digit minimum, so the digit-run regex cannot match
	 * anywhere in the UUID, and the value is kept as it is. Runs the copy of the shipped Mask Payment Card
	 * Numbers rule.
	 */
	@IsTest
	private static void shouldPreserveUuidShapedCorrelationIdOnLogEntryEvent()
	{
		registerShippedPaymentCardRuleOn(LogEntryEvent__e.SObjectType, LogEntryEvent__e.ParentTransactionId__c);
		String uuid = '3258728f-d54c-4cd3-81b3-efb5859e5958';
		LogEntryEvent__e event = new LogEntryEvent__e(ParentTransactionId__c = uuid);

		UTIL_FrameworkMasker.forRecord(event).apply();

		Assert.areEqual(uuid, event.ParentTransactionId__c, 'Expected the copy of MaskPaymentCard to keep a UUID-shaped correlation ID on LogEntryEvent__e');
	}

	/**
	 * @description Guards the exact case a user reported: a JSON payload inside `ApiCall__c.Request__c`
	 * with a `parentTransactionId` field whose value is `TID:` + 16 digits. Before the fix this was
	 * masked to `TID:[CARD_REDACTED]`. Since the fix, the digit-run regex matches the 16-digit run but
	 * the value fails the Luhn checksum, so it is kept. If this test ever fails, the bug users saw has
	 * come back. Runs the copy of the shipped Mask Payment Card Numbers rule.
	 */
	@IsTest
	private static void shouldPreserveParentTransactionIdInsideApiCallRequestJsonPayload()
	{
		registerShippedPaymentCardRuleOn(ApiCall__c.SObjectType, ApiCall__c.Request__c);
		String payload = '{"parentTransactionId":"TID:1234567890123456","correlationId":"3258728f-d54c-4cd3-81b3-efb5859e5958"}';
		ApiCall__c call = new ApiCall__c(Request__c = payload);

		UTIL_FrameworkMasker.forRecord(call).apply();

		Assert.isTrue(call.Request__c.contains('1234567890123456'),
				'Expected the copy of MaskPaymentCard to keep a Luhn-invalid 16-digit transaction ID inside the Request__c JSON; observed=' + call.Request__c);
		Assert.isFalse(call.Request__c.contains('[CARD_REDACTED]'), 'Expected the copy of MaskPaymentCard not to redact a Luhn-invalid digit run inside Request__c');
	}

	/**
	 * @description Saves an API call whose parameters hold a time in milliseconds and the 13-digit Visa test number, and
	 * reads it back. The save runs the real trigger, which masks the call. The time is kept, because a 13-digit number
	 * that starts with 1 is not a card number, and the card is hidden.
	 *
	 * Masking is switched on in the test, because an admin can switch it off. Only the copy of MaskPaymentCard runs,
	 * through one target on the parameters field, so the org's own rules and targets cannot change the result.
	 */
	@IsTest
	private static void shouldKeepAMillisecondTimestampAndHideAThirteenDigitCardWhenAnApiCallIsSaved()
	{
		TST_Factory.newFeatureFlag(UTIL_FrameworkMasker.FLAG_MASKING_FRAMEWORK_ENABLED);
		registerShippedPaymentCardRuleOn(ApiCall__c.SObjectType, ApiCall__c.RequestParameters__c);

		ApiCall__c call = (ApiCall__c)TST_Builder.of(ApiCall__c.SObjectType)
				.withOverride(ApiCall__c.ServiceName__c, SAVED_CALL_SERVICE_NAME)
				.withOverride(ApiCall__c.RequestParameters__c, PARAMETERS_WITH_A_TIMESTAMP_AND_A_CARD)
				.build();

		Assert.areEqual(PARAMETERS_WITH_THE_CARD_HIDDEN, ((ApiCall__c)new SEL_ApiCall().findById(call.Id))?.RequestParameters__c,
				'Expected the time to stay and the card to be hidden in the saved parameters');
	}

	/**
	 * @description Tests that MaskSwiftBic handles the 8-character BIC variant (no branch code).
	 */
	@IsTest
	private static void shouldMaskSwiftBic8Chars()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_SWIFT_BIC, 'BIC DEUTDEFF filed', 'BIC [BIC_REDACTED] filed');
	}

	/**
	 * @description Tests that MaskIban handles the UK IBAN format (different country code).
	 */
	@IsTest
	private static void shouldMaskUkIban()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_IBAN, 'IBAN GB82WEST12345698765432 sent', 'IBAN [IBAN_REDACTED] sent');
	}

	/**
	 * @description Tests that MaskHealthKeywords redacts every shipped keyword (diagnosis,
	 * mrn, rx_number, prescription, icd10, ndc, patient_id). Fails if one keyword is removed from
	 * the regex's list of choices by accident.
	 */
	@IsTest
	private static void shouldMaskEveryHealthKeyword()
	{
		Map<String, String> input = new Map<String, String>
		{
				'diagnosis' => 'hypertension',
				'mrn' => '123',
				'rx_number' => 'A1',
				'prescription' => 'drug',
				'icd10' => 'I10',
				'ndc' => '0000-0000-00',
				'patient_id' => '99',
				'note' => 'ok'
		};

		String output = applyRule(SEL_MaskingRule.RULE_MASK_HEALTH_KEYWORDS, JSON.serialize(input));
		Map<String, Object> parsed = (Map<String, Object>)JSON.deserializeUntyped(output);

		for(String phiKey : new List<String> {'diagnosis', 'mrn', 'rx_number', 'prescription', 'icd10', 'ndc', 'patient_id'})
		{
			Assert.areEqual(HEALTH_KEYWORDS_REPLACEMENT, parsed.get(phiKey), 'Expected the ' + phiKey + ' value to be redacted');
		}
		Assert.areEqual('ok', parsed.get('note'), 'Expected the non-PHI key to remain');
	}

	/**
	 * @description Tests that MaskJwt does NOT over-match a random base64 string that lacks
	 * the three-segment eyJ structure.
	 */
	@IsTest
	private static void shouldNotMaskNonJwtBase64String()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_JWT, 'id SGVsbG9Xb3JsZA== here', 'id SGVsbG9Xb3JsZA== here');
	}

	/**
	 * @description Tests that MaskAwsAccessKey recognises the ASIA (STS session token) prefix
	 * in addition to the AKIA permanent-key prefix.
	 */
	@IsTest
	private static void shouldMaskAwsSessionAccessKey()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_AWS_ACCESS_KEY, 'session ASIAIOSFODNN7EXAMPLE used', 'session [AWS_KEY_REDACTED] used');
	}

	/**
	 * @description Tests that MaskSecretKeys catches every shipped keyword in its regex: password,
	 * passwd, secret, token, api_key, authorization, bearer, client_secret, private_key, access_token,
	 * refresh_token.
	 */
	@IsTest
	private static void shouldMaskEverySecretKeyVariant()
	{
		Map<String, String> input = new Map<String, String>
		{
				'password' => 'p1',
				'passwd' => 'p2',
				'secret' => 's1',
				'token' => 't1',
				'api_key' => 'a1',
				'authorization' => 'o1',
				'bearer' => 'b1',
				'client_secret' => 'cs1',
				'private_key' => 'pk1',
				'access_token' => 'at1',
				'refresh_token' => 'rt1',
				'note' => 'ok'
		};

		String output = applyRule(SEL_MaskingRule.RULE_MASK_SECRET_KEYS, JSON.serialize(input));
		Map<String, Object> parsed = (Map<String, Object>)JSON.deserializeUntyped(output);

		List<String> secretKeys = new List<String>
		{
				'password', 'passwd', 'secret', 'token', 'api_key', 'authorization',
				'bearer', 'client_secret', 'private_key', 'access_token', 'refresh_token'
		};
		for(String secretKey : secretKeys)
		{
			Assert.areEqual(SECRET_KEYS_REPLACEMENT, parsed.get(secretKey), 'Expected the ' + secretKey + ' value to be redacted');
		}
		Assert.areEqual('ok', parsed.get('note'), 'Expected the non-secret key to remain');
	}

	/**
	 * @description Tests that MaskIpv4Private covers the 10.x/8 private range.
	 */
	@IsTest
	private static void shouldMaskIpv4Range10()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_IPV4_PRIVATE, 'router 10.0.0.1 here', 'router [IP_REDACTED] here');
	}

	/**
	 * @description Tests that MaskIpv4Private covers the 172.16.x.x-172.31.x.x private range
	 * at the lower boundary.
	 */
	@IsTest
	private static void shouldMaskIpv4Range172LowerBoundary()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_IPV4_PRIVATE, 'host 172.16.0.1 ok', 'host [IP_REDACTED] ok');
	}

	/**
	 * @description Tests that MaskIpv4Private covers the 172.16-31 private range at the upper
	 * boundary.
	 */
	@IsTest
	private static void shouldMaskIpv4Range172UpperBoundary()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_IPV4_PRIVATE, 'host 172.31.255.1 ok', 'host [IP_REDACTED] ok');
	}

	/**
	 * @description Tests that MaskIpv4Private does NOT match 172.15.x.x (outside the private
	 * range: 172.0.0.0-172.15.255.255 is public).
	 */
	@IsTest
	private static void shouldNotMaskIpv4Address172BelowPrivateRange()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_IPV4_PRIVATE, 'host 172.15.0.1 stays', 'host 172.15.0.1 stays');
	}

	/**
	 * @description Tests that MaskIpv4Private does NOT match 172.32.x.x (outside the private
	 * range: 172.32.0.0 and above is public).
	 */
	@IsTest
	private static void shouldNotMaskIpv4Address172AbovePrivateRange()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_IPV4_PRIVATE, 'host 172.32.0.1 stays', 'host 172.32.0.1 stays');
	}

	/**
	 * @description Tests that MaskIpv4Private covers the 127.x loopback range.
	 */
	@IsTest
	private static void shouldMaskIpv4Loopback()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_IPV4_PRIVATE, 'local 127.0.0.1 responds', 'local [IP_REDACTED] responds');
	}

	/**
	 * @description Tests that MaskUrlBasicAuth supports the http:// scheme as well as https://.
	 */
	@IsTest
	@SuppressWarnings('HttpUrlsUsage')
	private static void shouldMaskUrlBasicAuthOnHttpScheme()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_URL_BASIC_AUTH, 'ping http://admin:hunter2@api.local ok', 'ping http://[USER]:[PWD]@api.local ok');
	}

	/**
	 * @description Tests that MaskUrlBasicAuth leaves URLs without embedded credentials
	 * untouched.
	 */
	@IsTest
	private static void shouldNotMaskUrlWithoutBasicAuth()
	{
		assertRuleMasks(SEL_MaskingRule.RULE_MASK_URL_BASIC_AUTH, 'ping https://example.com/v1 ok', 'ping https://example.com/v1 ok');
	}

	/**
	 * @description Builds an in-memory copy of a shipped masking rule with the values its record file holds, taken
	 * from the table of copies in this class. The copy carries the rule's name and the package's namespace (none in an
	 * org without a namespace, as the installed record has it), so the masking engine treats it as the package's own
	 * rule. Tests use the copy instead of the org's record, because an admin may have changed the record. The name must
	 * be one the table holds: any other name fails the test that asked for it.
	 *
	 * @param developerName The name of the shipped rule, one of the rule name constants of SEL_MaskingRule
	 *
	 * @return The in-memory copy of the shipped rule, not saved
	 */
	public static MaskingRule__mdt buildShippedRuleCopy(String developerName)
	{
		Map<SObjectField, Object> shippedValues = SHIPPED_RULE_VALUES_BY_NAME.get(developerName);

		if(shippedValues == null)
		{
			Assert.fail('Expected MaskingRules_TEST to hold a copy of the shipped rule ' + developerName);
		}

		String packageNamespace = UTIL_System.getManagedPackageNamespace();
		TST_Builder.Builder builder = TST_Builder.of(MaskingRule__mdt.SObjectType)
				.withOverride(MaskingRule__mdt.DeveloperName, developerName)
				.withOverride(MaskingRule__mdt.NamespacePrefix, String.isBlank(packageNamespace) ? null : packageNamespace)
				.withoutInsertion(true);

		for(SObjectField field : shippedValues.keySet())
		{
			builder = builder.withOverride(field, shippedValues.get(field));
		}

		return (MaskingRule__mdt)builder.build();
	}

	/**
	 * @description True while the older card rule, MaskCreditCard, as the selector reads it, still masks the way it was
	 * shipped: its fingerprint equals the one stored on MaskPaymentCard. False when an admin changed a value that decides
	 * how it masks.
	 *
	 * @return True when the older card rule still masks the way it was shipped
	 */
	private static Boolean isPredecessorUntuned()
	{
		return SEL_MaskingRule.computeFingerprint(findShippedRule(SEL_MaskingRule.RULE_MASK_CREDIT_CARD))
				== findShippedRule(SEL_MaskingRule.RULE_MASK_PAYMENT_CARD).ReplacesFingerprint__c;
	}

	/**
	 * @description True while the newer card rule, MaskPaymentCard, as the selector reads it, still masks the way it was
	 * shipped: its fingerprint equals the one stored on it. False when an admin changed a value that decides how it
	 * masks.
	 *
	 * @return True when the newer card rule still masks the way it was shipped
	 */
	private static Boolean isSuccessorUntuned()
	{
		MaskingRule__mdt successor = findShippedRule(SEL_MaskingRule.RULE_MASK_PAYMENT_CARD);
		return SEL_MaskingRule.computeFingerprint(successor) == successor.ShippedFingerprint__c;
	}

	/**
	 * @description True when the masking engine skips the older card rule because the newer one replaces it.
	 *
	 * @return True when the older card rule is in the engine's set of replaced rules
	 */
	private static Boolean isOlderCardRuleReplaced()
	{
		List<MaskingRule__mdt> allRules = new SEL_MaskingTarget().getAllRulesById().values();
		String olderRuleName = SEL_MaskingRule.resolveQualifiedDeveloperName(findShippedRule(SEL_MaskingRule.RULE_MASK_CREDIT_CARD));

		return SEL_MaskingRule.findSupersededRuleNames(allRules).contains(olderRuleName);
	}

	/**
	 * @description Checks what must hold for the card rules in every org, whatever an admin changed. Each of the four
	 * targets of the older card rule is installed. The newer rule replaces the older one exactly while the newer rule is
	 * on and both rules still mask the way they were shipped. The failure action and the on or off state of the older
	 * rule play no part. When the older rule is replaced, the engine skips it, so its targets that are on mask nothing.
	 */
	private static void assertCardRulesHoldInAnyOrg()
	{
		Set<String> shippedTargetNames = new Set<String>();

		for(MaskingTarget__mdt target : findShippedTargets())
		{
			shippedTargetNames.add(target.DeveloperName);
		}

		for(String targetName : OLDER_CARD_RULE_TARGET_NAMES)
		{
			Assert.isTrue(shippedTargetNames.contains(targetName), 'Expected the shipped target ' + targetName + ' to be installed');
		}

		Boolean shouldBeReplaced = findShippedRule(SEL_MaskingRule.RULE_MASK_PAYMENT_CARD).IsActive__c == true && isSuccessorUntuned() && isPredecessorUntuned();

		Assert.areEqual(shouldBeReplaced, isOlderCardRuleReplaced(),
				'Expected the newer card rule to replace the older one exactly while the newer rule is on and both still mask as shipped');
	}

	/**
	 * @description Builds the copy of a card rule with the given on or off state and failure action. Every other value
	 * is the one the package ships.
	 *
	 * @param developerName The name of the card rule, MaskPaymentCard or MaskCreditCard
	 * @param isActive The IsActive__c value of the copy
	 * @param failureAction The FailureAction__c value of the copy
	 *
	 * @return The in-memory copy
	 */
	private static MaskingRule__mdt buildCardRuleCopy(String developerName, Boolean isActive, String failureAction)
	{
		MaskingRule__mdt copy = buildShippedRuleCopy(developerName);
		copy.IsActive__c = isActive;
		copy.FailureAction__c = failureAction;
		return copy;
	}

	/**
	 * @description Builds a copy of every shipped rule as an admin might have changed it: a new pattern and replacement,
	 * the other failure action, and the other on or off state.
	 *
	 * @return The changed copies, one for each shipped rule
	 */
	private static List<MaskingRule__mdt> buildCopiesChangedByAnAdmin()
	{
		List<MaskingRule__mdt> changedRules = new List<MaskingRule__mdt>();

		for(String ruleName : SHIPPED_RULE_VALUES_BY_NAME.keySet())
		{
			MaskingRule__mdt changed = buildShippedRuleCopy(ruleName);
			changed.Pattern__c = PATTERN_CHANGED_BY_AN_ADMIN;
			changed.Replacement__c = REPLACEMENT_CHANGED_BY_AN_ADMIN;
			changed.FailureAction__c = changed.FailureAction__c == SEL_MaskingRule.FAILURE_BLOCK_DML
					? SEL_MaskingRule.FAILURE_WRITE_FAILURE_MARKER
					: SEL_MaskingRule.FAILURE_BLOCK_DML;
			changed.IsActive__c = changed.IsActive__c != true;
			changedRules.add(changed);
		}

		return changedRules;
	}

	/**
	 * @description Makes the target selector read the given rules in place of the rules installed in the org.
	 *
	 * @param rules The rules the selector reads from now on
	 */
	private static void registerRules(List<MaskingRule__mdt> rules)
	{
		Map<String, MaskingRule__mdt> rulesByName = new Map<String, MaskingRule__mdt>();

		for(MaskingRule__mdt rule : rules)
		{
			rulesByName.put(rule.DeveloperName, rule);
		}

		SEL_MaskingTarget.allRulesOverrideForTest = rulesByName;
		SEL_MaskingTarget.cachedRulesById = null;
	}

	/**
	 * @description Makes the target selector read the copies of every shipped rule in place of the rules installed in
	 * the org.
	 */
	private static void registerEveryShippedRuleCopy()
	{
		List<MaskingRule__mdt> copies = new List<MaskingRule__mdt>();

		for(String ruleName : SHIPPED_RULE_VALUES_BY_NAME.keySet())
		{
			copies.add(buildShippedRuleCopy(ruleName));
		}

		registerRules(copies);
	}

	/**
	 * @description Makes the target selector read only the two given card rules and the four targets of the older rule
	 * in place of the records installed in the org. Whether the targets are on plays no part in whether the newer rule
	 * replaces the older one, so the targets keep the value the test builder gives them.
	 *
	 * @param newer The copy of MaskPaymentCard
	 * @param older The copy of MaskCreditCard
	 */
	private static void registerCardRules(MaskingRule__mdt newer, MaskingRule__mdt older)
	{
		Map<String, MaskingTarget__mdt> targetsByName = new Map<String, MaskingTarget__mdt>();

		for(String targetName : OLDER_CARD_RULE_TARGET_NAMES)
		{
			targetsByName.put(targetName, (MaskingTarget__mdt)TST_Builder.of(MaskingTarget__mdt.SObjectType)
					.withOverride(MaskingTarget__mdt.DeveloperName, targetName)
					.withOverride(MaskingTarget__mdt.NamespacePrefix, older.NamespacePrefix)
					.withOverride(MaskingTarget__mdt.Rule__c, older.Id)
					.withoutInsertion(true)
					.build());
		}

		registerRules(new List<MaskingRule__mdt> {newer, older});
		SEL_MaskingTarget.allTargetsOverrideForTest = targetsByName;
	}

	/**
	 * @description Makes the masking engine run only the copy of MaskPaymentCard, through one active target on the given
	 * field. The org's own rules and targets are hidden, so a rule or target an admin switched on cannot change what the
	 * engine does.
	 *
	 * @param sObjectType The object the target names
	 * @param field The field the target names
	 */
	private static void registerShippedPaymentCardRuleOn(SObjectType sObjectType, SObjectField field)
	{
		MaskingRule__mdt rule = buildShippedRuleCopy(SEL_MaskingRule.RULE_MASK_PAYMENT_CARD);
		String objectName = UTIL_SObjectDescribe.getObjectNameFromType(sObjectType);

		registerRules(new List<MaskingRule__mdt> {rule});
		SEL_MaskingTarget.allTargetsOverrideForTest = new Map<String, MaskingTarget__mdt>();

		TST_Mock.of(MaskingTarget__mdt.SObjectType)
				.withOverride(MaskingTarget__mdt.IsActive__c, true)
				.withOverride(MaskingTarget__mdt.SObjectType__c, objectName)
				.withOverride(MaskingTarget__mdt.Field__c, objectName + UTIL_String.DOT + UTIL_SObjectDescribe.getCachedFieldName(field))
				.withOverride(MaskingTarget__mdt.Rule__c, rule)
				.build();
	}

	/**
	 * @description Loads the package's own shipped MaskingRule__mdt through the framework's selector,
	 * which reads getAll(), or the rules a test registered in its place. That is what the engine reads,
	 * and the only input shape SEL_MaskingRule.computeFingerprint accepts (getAll() cuts LongTextArea
	 * values, and SOQL does not). Matches by namespace: an org-local copy that shares a packaged
	 * DeveloperName is never picked, in any packaging context. Fails the test with a clear message when
	 * the rule is not installed.
	 *
	 * @param developerName The rule's DeveloperName
	 *
	 * @return The installed packaged rule (never null: a missing rule fails the test)
	 */
	private static MaskingRule__mdt findShippedRule(String developerName)
	{
		String packageNamespace = UTIL_System.getManagedPackageNamespace() ?? UTIL_String.EMPTY;
		MaskingRule__mdt found;

		for(MaskingRule__mdt rule : new SEL_MaskingTarget().getAllRulesById().values())
		{
			if(rule.DeveloperName == developerName && (rule.NamespacePrefix ?? UTIL_String.EMPTY) == packageNamespace)
			{
				found = rule;
				break;
			}
		}

		Assert.isNotNull(found, 'Expected the shipped rule ' + developerName + ' to be installed for this test to run');
		return found;
	}

	/**
	 * @description Loads the package's own shipped masking targets through the framework's selector, matched by
	 * namespace, so a target an admin wrote in the org is never counted.
	 *
	 * @return Every shipped target, on or off
	 */
	private static List<MaskingTarget__mdt> findShippedTargets()
	{
		String packageNamespace = UTIL_System.getManagedPackageNamespace() ?? UTIL_String.EMPTY;
		List<MaskingTarget__mdt> shipped = new List<MaskingTarget__mdt>();

		for(MaskingTarget__mdt target : new SEL_MaskingTarget().getAllTargets())
		{
			if((target.NamespacePrefix ?? UTIL_String.EMPTY) == packageNamespace)
			{
				shipped.add(target);
			}
		}

		return shipped;
	}

	/**
	 * @description Applies the copy of a shipped rule to an input string, with the UTIL_String helper that matches the
	 * rule's mode. The copy holds the values the package ships, whatever the org's own record holds.
	 *
	 * @param developerName The rule's DeveloperName
	 * @param input The input to mask
	 *
	 * @return The masked output
	 */
	private static String applyRule(String developerName, String input)
	{
		MaskingRule__mdt rule = buildShippedRuleCopy(developerName);

		if(rule.Mode__c == SEL_MaskingRule.MODE_REGEX)
		{
			return UTIL_String.maskWithRegex(input, rule.Pattern__c, rule.Replacement__c, rule.CaseSensitive__c);
		}

		if(rule.Mode__c == SEL_MaskingRule.MODE_CREDIT_CARD)
		{
			return UTIL_String.maskWithLuhnValidatedRegex(input, rule.Pattern__c, rule.Replacement__c, rule.CaseSensitive__c);
		}

		if(rule.Mode__c == SEL_MaskingRule.MODE_JSON_KEY)
		{
			return UTIL_String.maskJsonKeys(input, rule.Pattern__c, rule.Replacement__c, rule.CaseSensitive__c);
		}

		return UTIL_String.maskExactMatch(input, rule.Pattern__c, rule.Replacement__c);
	}

	/**
	 * @description Asserts that applying the copy of a shipped rule to `input` produces `expected`.
	 *
	 * @param developerName The rule's DeveloperName
	 * @param input The input to mask
	 * @param expected The expected masked output
	 */
	private static void assertRuleMasks(String developerName, String input, String expected)
	{
		String output = applyRule(developerName, input);

		Assert.areEqual(expected, output, 'Expected ' + developerName + ' to produce the expected masked output');
	}
}
