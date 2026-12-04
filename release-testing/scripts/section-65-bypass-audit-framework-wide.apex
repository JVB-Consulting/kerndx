// =============================================================================
// Section 65: Framework-Wide Bypass Audit (subscriber-observable behaviour) — Launch
// =============================================================================
// Org: ${SF_SUBSCRIBER_ORG_ALIAS}
// Package: kern (managed)
//
// Launch half of the section-65 launch + verify split. The audit trail persists
// asynchronously (LogEntryEvent__e delivery + TRG_PersistLogEntry), so emission
// and verification must run in separate transactions — same reason as the
// section-66/66b split. A single-transaction script only passed when platform-
// event delivery happened to outrun its own SOQL, which is why this section was
// historically flaky inside the Phase 2 suite.
//
// Exercises the four global bypass surfaces (trigger, query, DML, validation),
// the three lower-level saves, the two test builders, a refused level change and
// a level set by a commitWork override,
// asserts the `BypassAudit_Enabled` kill-switch ships default-on, and persists a
// `kern__Foobar__c` handoff row carrying the verification window start, the
// emitting user, the random target of 65h and the names 65j to 65m made for
// `section-65b-bypass-audit-verify.apex`.
//
// SCOPE — subscriber-observable only. This script does NOT call
// `kern.UTIL_BypassAudit` directly; that helper is framework-internal (`public`,
// not `global`) and subscribers cannot reference it. The audit trail is the
// observable contract — the verify half checks the trail lands when subscribers
// use the documented global APIs (`TRG_Base`, `QRY_Builder`, `DML_Builder`,
// `UTIL_ValidationRule`).
//
// More checks, proved by the verify half:
//   65j — a `kern.TST_Builder` save of a Product2 writes a
//         `system-mode:Product2` bypass entry whose caller is the script. The
//         product is deleted at once.
//   65k — a `kern.TST_Factory.insertUser` call writes a `system-mode:User`
//         bypass entry whose caller is the script. The insert is rolled back to
//         a savepoint, so no user stays.
//   65l — your own class that extends `kern.DML_Transaction` and calls
//         `setAccessLevel` inside `onDMLStarting` gets
//         `kern.UTIL_Exceptions.IllegalStateException` from `commitWork`, and
//         its Contact is not saved.
//   65m — your own class that extends `kern.DML_Transaction` and overrides
//         `commitWork(Boolean enforceSharing)` to set user mode, as the DML
//         guide teaches, saves in user mode even when system mode was set
//         before: its Opportunity save writes no `system-mode:Opportunity`
//         bypass entry. The Opportunity is deleted at once.
//   65i — the three lower-level saves write a bypass entry:
//         `kern.DML_Transaction.setAccessLevel(AccessLevel.SYSTEM_MODE)`,
//         `kern.DML_Transaction.commitWork(false)` and `kern.PROC_ExecuteDML`
//         built with `AccessLevel.SYSTEM_MODE`.
//   65h — a bypass entry is kept when the org's log level is ERROR. The launch
//         sets the org-wide `kern__LogSetting__c` threshold to ERROR, makes one
//         trigger bypass whose target is a new random name (so the entry is a new
//         `detail:bypass:` row), then puts the threshold back in a `finally`.
//         The threshold applies to application logs only; bypass entries are
//         kept at every level while logging is on.
//
// Run (two stages, ~30s apart for PE delivery):
//   sf apex run -o $SF_SUBSCRIBER_ORG_ALIAS -f release-testing/scripts/section-65-bypass-audit-framework-wide.apex
//   (wait ~10-60s for LogEntryEvent__e delivery + TRG_PersistLogEntry persistence)
//   sf apex run -o $SF_SUBSCRIBER_ORG_ALIAS -f release-testing/scripts/section-65b-bypass-audit-verify.apex
// =============================================================================

// Reset state on the global bypass surfaces — guarantees a clean audit trail
// for this section's assertions
kern.TRG_Base.clearAllBypasses();
kern.TRG_Base.clearAllActionBypasses();
kern.UTIL_ValidationRule.clearAllBypasses();

// Allow the framework's audit log entries to publish in the script context
kern.LOG_Builder.ignoreTestMode = true;

Datetime sectionStart = Datetime.now().addSeconds(-1);

// Test 65a (emit): Trigger-surface emission via TRG_Base.bypass / clearBypass
{
	kern.TRG_Base.bypass(Account.SObjectType);
	kern.TRG_Base.clearBypass(Account.SObjectType);
}

// Test 65b (emit): Query-surface emission via QRY_Builder.withSystemMode —
// the verify half expects the object-qualified target `system-mode:Account`
{
	kern.QRY_Builder.selectFrom(Account.SObjectType).withSystemMode().toList();
}

// Test 65c (emit): Query-surface emission via QRY_Builder.bypassSharing —
// the verify half expects the object-qualified target `sharing:Account`
{
	kern.QRY_Builder.selectFrom(Account.SObjectType).bypassSharing().toList();
}

// Test 65d (emit): DML-surface emission via DML_Builder.withSystemMode — the
// verify half expects `system-mode:Account` with operation=insert, rowCount=1
{
	Account record = new Account(Name = 'Test 65d', Phone = '555-0165', Industry = 'Technology');
	kern.DML_Builder.newTransaction().doInsert(record).withSystemMode().execute();
}

// Test 65e (emit): Validation-surface emission via UTIL_ValidationRule.bypassObject
{
	kern.UTIL_ValidationRule.bypassObject('Account');
	kern.UTIL_ValidationRule.clearBypass('Account');
}

// Test 65i (emit): the three lower-level saves, called as your own code would call
// them. Each writes one bypass entry. Contact keeps their targets apart from the
// Account entries above. The verify half expects `system-mode:Contact`,
// `sharing:Contact` and a bare `system-mode` with operation=insert, each with a
// caller that is not the framework's fallback.
{
	kern.DML_Transaction systemModeTransaction = new kern.DML_Transaction();
	systemModeTransaction.setAccessLevel(AccessLevel.SYSTEM_MODE);
	systemModeTransaction.doInsert(new Contact(LastName = 'Test 65i system mode'));
	systemModeTransaction.commitWork();

	kern.DML_Transaction sharingTransaction = new kern.DML_Transaction();
	sharingTransaction.doInsert(new Contact(LastName = 'Test 65i sharing'));
	sharingTransaction.commitWork(false);

	new kern.PROC_ExecuteDML(kern.DML_Builder.DatabaseOperation.DML_INSERT, true, AccessLevel.SYSTEM_MODE);
}

// Test 65j (emit): a TST_Builder save from anonymous Apex. Outside a test the
// builder saves in system mode and records that choice, so the save writes one
// `system-mode:Product2` bypass entry whose caller is the script (AnonymousBlock).
// No other release script saves Product2 in system mode or through a builder, so
// the entry cannot be a repeat counted on another section's rollup row. The
// product is deleted again at once; its bypass entry stays.
final String BUILDER_PRODUCT_NAME = 'Section65Builder' + EncodingUtil.convertToHex(Crypto.generateAesKey(128)).left(16);
Boolean isBuilderProductSaved = false;
String builderSaveProblem;
try
{
	Product2 builderProduct = (Product2)kern.TST_Builder.of(Product2.SObjectType)
			.withOverride(Product2.Name, BUILDER_PRODUCT_NAME)
			.build();
	isBuilderProductSaved = builderProduct.Id != null;
	delete builderProduct;
}
catch(Exception builderSaveError)
{
	builderSaveProblem = builderSaveError.getTypeName() + ': ' + builderSaveError.getMessage();
}
if(isBuilderProductSaved)
{
	System.debug('PASS: 65j-launch — TST_Builder saved and the script deleted Product2 ' + BUILDER_PRODUCT_NAME);
}
else
{
	System.debug('FAIL: 65j-launch — TST_Builder did not save Product2 ' + BUILDER_PRODUCT_NAME
			+ (builderSaveProblem == null ? '' : '; error: ' + builderSaveProblem));
}

// Test 65k (emit): a TST_Factory user insert from anonymous Apex. Outside a test
// the factory writes one `system-mode:User` bypass entry before its insert. A user
// cannot be deleted, so the insert runs after a savepoint and is rolled back at
// once: no user stays in the org. The bypass entry is published at once, so the
// rollback does not remove it. No other release script saves a User in system
// mode or through a builder.
final String FACTORY_USER_PROFILE = 'Standard User';
Boolean isFactoryUserSaved = false;
String factoryUsername;
String factoryInsertProblem;
Savepoint beforeFactoryUser = Database.setSavepoint();
try
{
	User factoryUser = kern.TST_Factory.insertUser(FACTORY_USER_PROFILE);
	isFactoryUserSaved = factoryUser.Id != null;
	factoryUsername = factoryUser.Username;
}
catch(Exception factoryInsertError)
{
	factoryInsertProblem = factoryInsertError.getTypeName() + ': ' + factoryInsertError.getMessage();
}
finally
{
	Database.rollback(beforeFactoryUser);
}
if(isFactoryUserSaved)
{
	System.debug('PASS: 65k-launch — TST_Factory inserted the user ' + factoryUsername + ' and the script rolled the insert back');
}
else
{
	System.debug('FAIL: 65k-launch — TST_Factory did not insert a ' + FACTORY_USER_PROFILE + ' user'
			+ (factoryInsertProblem == null ? '' : '; error: ' + factoryInsertProblem));
}

// Test 65l: your own class that extends kern.DML_Transaction and changes the access
// level inside the hook onDMLStarting, while its save runs. The package refuses the
// change: commitWork throws kern.UTIL_Exceptions.IllegalStateException and saves
// nothing. The handoff carries the name of the Contact the save tried to insert,
// and the verify half proves by query that no Contact has that name.
class Section65LevelChangeTransaction extends kern.DML_Transaction
{
	public override void onDMLStarting()
	{
		// The type is written in full, as the DML guide says.
		setAccessLevel(System.AccessLevel.SYSTEM_MODE);
	}
}
final String REFUSED_SAVE_NAME = 'Section65Refused' + EncodingUtil.convertToHex(Crypto.generateAesKey(128)).left(16);
String refusedSaveOutcome;
String refusedSaveMessage;
try
{
	Section65LevelChangeTransaction levelChangeTransaction = new Section65LevelChangeTransaction();
	levelChangeTransaction.doInsert(new Contact(LastName = REFUSED_SAVE_NAME));
	levelChangeTransaction.commitWork();
	refusedSaveOutcome = 'commitWork returned without an exception';
}
catch(kern.UTIL_Exceptions.IllegalStateException refusal)
{
	refusedSaveOutcome = refusal.getTypeName();
	refusedSaveMessage = refusal.getMessage();
}
catch(Exception otherError)
{
	refusedSaveOutcome = otherError.getTypeName() + ': ' + otherError.getMessage();
}
System.debug('65l-launch — commitWork with a level change inside onDMLStarting ended with: ' + refusedSaveOutcome);

// Test 65m (emit): the pattern the DML guide teaches for setting the level of every
// save of your own class. The class overrides commitWork(Boolean enforceSharing),
// sets user mode, then calls super.commitWork(enforceSharing). It is the guide's
// example with only the class name changed. The script calls the no-argument
// commitWork(), which passes through the override too. Before that call the script
// sets system mode on the transaction, so the override's level must replace it: a
// save in system mode would write a `system-mode:Opportunity` bypass entry, and the
// verify half proves no such entry came from this run. No other release script saves
// an Opportunity. The Opportunity is deleted again at once.
public with sharing class Section65UserModeTransaction extends kern.DML_Transaction
{
	public override void commitWork(Boolean enforceSharing)
	{
		setAccessLevel(System.AccessLevel.USER_MODE);
		super.commitWork(enforceSharing);
	}
}
final String USER_MODE_SAVE_NAME = 'Section65UserMode' + EncodingUtil.convertToHex(Crypto.generateAesKey(128)).left(16);
Boolean isUserModeSaveDone = false;
String userModeSaveProblem;
try
{
	Opportunity userModeOpportunity = new Opportunity(Name = USER_MODE_SAVE_NAME, StageName = 'Prospecting', CloseDate = Date.today());
	Section65UserModeTransaction userModeTransaction = new Section65UserModeTransaction();
	userModeTransaction.setAccessLevel(AccessLevel.SYSTEM_MODE);
	userModeTransaction.doInsert(userModeOpportunity);
	userModeTransaction.commitWork();
	isUserModeSaveDone = userModeOpportunity.Id != null;
	if(isUserModeSaveDone)
	{
		delete userModeOpportunity;
	}
}
catch(Exception userModeSaveError)
{
	userModeSaveProblem = userModeSaveError.getTypeName() + ': ' + userModeSaveError.getMessage();
}
if(isUserModeSaveDone)
{
	System.debug('PASS: 65m-launch — the save through the commitWork override saved Opportunity ' + USER_MODE_SAVE_NAME
			+ ' and the script deleted it');
}
else
{
	System.debug('FAIL: 65m-launch — the commitWork override did not save Opportunity ' + USER_MODE_SAVE_NAME
			+ (userModeSaveProblem == null ? '' : '; error: ' + userModeSaveProblem));
}

// Test 65h (emit): a bypass made while the org's log level is ERROR. The target
// is a new random name, so its entry is a new `detail:bypass:` row the verify
// half can find. The threshold goes back to its starting value in the `finally`,
// whatever happens in between; when the org had no org-wide row, the row this
// block made is deleted again.
final String ERROR_LEVEL = System.LoggingLevel.ERROR.name();
final String ERROR_LEVEL_TARGET = 'Section65ErrorLevel' + EncodingUtil.convertToHex(Crypto.generateAesKey(128)).left(16);
kern__LogSetting__c orgLogSetting = kern__LogSetting__c.getOrgDefaults();
Boolean isNewOrgLogSetting = orgLogSetting.Id == null;
String startingThreshold = orgLogSetting.kern__LogLevelThreshold__c;
String thresholdInForce;
String errorLevelProblem;
try
{
	orgLogSetting.SetupOwnerId = UserInfo.getOrganizationId();
	orgLogSetting.kern__LogLevelThreshold__c = ERROR_LEVEL;
	upsert orgLogSetting;
	thresholdInForce = kern__LogSetting__c.getInstance().kern__LogLevelThreshold__c;
	kern.TRG_Base.bypass(ERROR_LEVEL_TARGET);
	kern.TRG_Base.clearBypass(ERROR_LEVEL_TARGET);
}
catch(Exception errorLevelError)
{
	errorLevelProblem = errorLevelError.getMessage();
}
finally
{
	if(isNewOrgLogSetting)
	{
		if(orgLogSetting.Id != null)
		{
			delete orgLogSetting;
		}
	}
	else
	{
		orgLogSetting.kern__LogLevelThreshold__c = startingThreshold;
		update orgLogSetting;
	}
}
kern__LogSetting__c restoredLogSetting = kern__LogSetting__c.getOrgDefaults();
Boolean isThresholdRestored = isNewOrgLogSetting
		? restoredLogSetting.Id == null
		: startingThreshold == restoredLogSetting.kern__LogLevelThreshold__c;
if(errorLevelProblem == null && ERROR_LEVEL.equals(thresholdInForce) && isThresholdRestored)
{
	System.debug('PASS: 65h-launch — bypass of ' + ERROR_LEVEL_TARGET + ' made at log level ERROR; threshold restored to '
			+ (isNewOrgLogSetting ? 'no org-wide row (the row made was deleted)' : startingThreshold));
}
else
{
	System.debug('FAIL: 65h-launch — level in force for the running user: ' + thresholdInForce + ' (expected ERROR; a user or profile'
			+ ' row of kern__LogSetting__c wins over the org-wide row); threshold restored: ' + isThresholdRestored
			+ (errorLevelProblem == null ? '' : '; error: ' + errorLevelProblem));
}

// Persist the handoff row the verify half reads: the verification window start,
// the emitting user (persisted audit rows carry kern__UserId__c = emitting
// user; CreatedById is the Automated Process user — section-50b FINDING A37),
// the random target of 65h, the product name and username of 65j and 65k, the
// Contact name, outcome and message of 65l, and the Opportunity name of 65m.
kern__Foobar__c handoff = new kern__Foobar__c(
		Name = 'Section65BypassAudit_' + String.valueOf(System.currentTimeMillis()),
		kern__TextAreaLong__c = JSON.serialize(new Map<String, Object>
		{
				'windowStartMs' => sectionStart.getTime(),
				'launchUserId' => UserInfo.getUserId(),
				'errorLevelTarget' => ERROR_LEVEL_TARGET,
				'builderProductName' => BUILDER_PRODUCT_NAME,
				'factoryUsername' => factoryUsername,
				'refusedSaveName' => REFUSED_SAVE_NAME,
				'refusedSaveOutcome' => refusedSaveOutcome,
				'refusedSaveMessage' => refusedSaveMessage,
				'userModeSaveName' => USER_MODE_SAVE_NAME
		}));
insert handoff;
System.debug('PASS: 65-launch — bypass exercises emitted on trigger/query/DML/validation surfaces; handoff persisted');

// Test 65f: Kill-switch contract — `BypassAudit_Enabled` ships active so the
// audit trail flows without subscriber configuration; subscribers can disable
// in noisy environments via a `FeatureFlagStrategy__mdt` override on the
// `kern__BypassAudit_Enabled` `FeatureFlag__mdt` record. Synchronous check —
// stays in the launch half because it needs no persistence wait.
if(kern.UTIL_FeatureFlag.isEnabled('BypassAudit_Enabled'))
{
	System.debug('PASS: 65f — BypassAudit_Enabled flag defaults to true');
}
else
{
	System.debug('FAIL: 65f — BypassAudit_Enabled flag should default to true');
}

System.debug('Section 65 (launch): complete');
