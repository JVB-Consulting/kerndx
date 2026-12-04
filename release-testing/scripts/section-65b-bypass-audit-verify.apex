// =============================================================================
// Section 65b: Framework-Wide Bypass Audit — Verify
// =============================================================================
// Org: ${SF_SUBSCRIBER_ORG_ALIAS}
// Package: kern (managed)
//
// Verification half of the section-65 launch + verify split. Section 65
// exercised the four global bypass surfaces and persisted a `kern__Foobar__c`
// handoff row carrying the verification window start + the emitting user.
//
// This script reads the handoff, polls `kern__LogEntry__c` for the BypassEvent
// rows the launch emitted, then asserts:
//   65a — trigger-object surface emission (object-qualified key
//         `trigger-object|Account`, unchanged target shape)
//   65b — query surface: object-qualified target `system-mode:Account` with
//         `object` context naming the queried object (operation=query asserted
//         only on a fresh detail row — see ROLLUP CONTEXT)
//   65c — query surface: object-qualified target `sharing:Account`
//   65d — dml surface: object-qualified target `system-mode:Account`; when this
//         window holds a fresh `detail:bypass:` row for the key, additionally
//         asserts operation=insert + submitted rowCount=1 (rollup-only windows
//         relax to target/object presence — see ROLLUP CONTEXT)
//   65e — validation surface emission (object-qualified key
//         `validation|object:Account`, unchanged target shape)
//   65g — flood control: `detail:bypass:` / `rollup:bypass:` fingerprint rows
//   65h — the bypass the launch made at log level ERROR is kept: a new
//         `detail:bypass:` row whose target is the random name the handoff
//         carries (surface trigger-object, action BYPASS)
//   65i — the three lower-level saves: `dml|system-mode:Contact`,
//         `dml|sharing:Contact` and a bare `dml|system-mode` (operation=insert on
//         a fresh detail row), each with a `kern__ClassMethod__c` that is not the
//         framework's fallback caller (built from a class token, never typed)
//   65j — a `kern.TST_Builder` save: `dml|system-mode:Product2` with the caller
//         `AnonymousBlock` (operation=insert, rowCount=1 on a fresh detail row),
//         and no product with the handoff's name left
//   65k — a `kern.TST_Factory.insertUser` call: `dml|system-mode:User` with the
//         caller `AnonymousBlock` (operation=insert, rowCount=1 on a fresh detail
//         row), and no user with the handoff's username left
//   65l — the level change inside `onDMLStarting` was refused with
//         `kern.UTIL_Exceptions.IllegalStateException` (the name built from a
//         class token) and its message, and no Contact with the handoff's name
//         was saved
//   65m — the save through the guide's `commitWork(Boolean enforceSharing)`
//         override ran in user mode: no `dml|system-mode:Opportunity` and no
//         `dml|sharing:Opportunity` entry in the window, although the launch set
//         system mode before the call, and no Opportunity with the handoff's
//         name left
//
// POLL BUDGET: 60s nominal, effectively bounded by the 8000ms CPU-spin guard
// (~4 intervals); the runner's 30s pre-wait absorbs normal platform-event
// delivery latency, so the in-script poll only covers the tail.
//
// ROLLUP CONTEXT: all anonymous Apex resolves to caller `AnonymousBlock`, so
// bypass fingerprints collide ACROSS suite sections (e.g. section 35g emits the
// same `dml|system-mode:Account` identity earlier in a full Phase 2 run). A
// flood-control rollup bump keeps the FIRST occurrence's context, so a
// rollup-only window must not assert operation/rowCount — those values belong
// to whichever emission created the rollup row. The `detailKeys` set tracks
// which surface|target keys landed a fresh detail row in THIS window; only
// those get the full operation-context assertion. Target/object presence is
// asserted either way — the object-qualified fingerprint itself is the
// qualified-target contract, and a `system-mode:Account` rollup can only ever
// have been created by an object-qualified emission.
//
// Window scoping uses LastModifiedDate, not CreatedDate: under flood control a
// re-run in the same org increments the existing rollup rows (bumping
// LastModifiedDate) rather than inserting fresh detail rows. Emitting-user
// scoping uses kern__UserId__c, NOT CreatedById: persisted log rows are
// CreatedBy the Automated Process user (platform-event trigger) — section-50b
// FRAMEWORK FINDING A37.
//
// Run:
//   sf apex run -o $SF_SUBSCRIBER_ORG_ALIAS -f release-testing/scripts/section-65b-bypass-audit-verify.apex
// Prerequisites: section-65 launched in this org within the last few minutes,
//   with >= ~10-30s elapsed for platform-event delivery. NOTE: this verify
//   CONSUMES the handoff row — after a failed verify, re-launch section-65
//   before retrying.
// =============================================================================

final Integer POLL_BUDGET_MS = 60000;
final Integer POLL_INTERVAL_MS = 2000;
final String SURFACE_TRIGGER_OBJECT = 'trigger-object';
final String ACTION_BYPASS = 'BYPASS';
// 65i: the caller the framework records when it finds no frame outside the package.
// Built from a class token, so the package's namespace is never typed here.
final String PACKAGE_CLASS_NAME = kern.TRG_Base.class.getName();
final String FALLBACK_CALLER = (PACKAGE_CLASS_NAME.contains('.') ? PACKAGE_CLASS_NAME.substringBefore('.') + '.' : '') + 'UTIL_BypassAudit.emit';
final List<String> LOWER_LEVEL_SAVE_KEYS = new List<String> {'dml|system-mode:Contact', 'dml|sharing:Contact', 'dml|system-mode'};
// 65j and 65k: the test builders' saves, and the caller every anonymous script has.
final String BUILDER_SAVE_KEY = 'dml|system-mode:Product2';
final String FACTORY_INSERT_KEY = 'dml|system-mode:User';
final String ANONYMOUS_CALLER = 'AnonymousBlock';
// 65l: the exception the package throws when a level change is refused. Built from a class token.
final String REFUSAL_TYPE_NAME = kern.UTIL_Exceptions.IllegalStateException.class.getName();
// 65l: the message of that exception, quoted from the package.
final String REFUSAL_MESSAGE = 'The access level cannot be changed while the save is running. Set it before calling commitWork.';
// 65m: the entries a save of an Opportunity would write if it ran in system mode or ignored record sharing.
final List<String> USER_MODE_SAVE_FORBIDDEN_KEYS = new List<String> {'dml|system-mode:Opportunity', 'dml|sharing:Opportunity'};

try
{
	List<kern__Foobar__c> handoffRows =
	[
			SELECT Id,
					Name,
					kern__TextAreaLong__c
			FROM kern__Foobar__c
			WHERE Name LIKE 'Section65BypassAudit_%'
			ORDER BY CreatedDate DESC
			LIMIT 1
	];

	if(handoffRows.isEmpty())
	{
		System.debug('FAIL: 65b-verify — no Section65BypassAudit_% handoff row found; was section-65 launched first?');
	}
	else
	{
		Map<String, Object> handoff = (Map<String, Object>)JSON.deserializeUntyped(handoffRows[0].kern__TextAreaLong__c);
		Datetime windowStart = Datetime.newInstance(Long.valueOf(String.valueOf(handoff.get('windowStartMs'))));
		String launchUserId = (String)handoff.get('launchUserId');
		String errorLevelTarget = (String)handoff.get('errorLevelTarget');
		String builderProductName = (String)handoff.get('builderProductName');
		String factoryUsername = (String)handoff.get('factoryUsername');
		String refusedSaveName = (String)handoff.get('refusedSaveName');
		String refusedSaveOutcome = (String)handoff.get('refusedSaveOutcome');
		String refusedSaveMessage = (String)handoff.get('refusedSaveMessage');
		String userModeSaveName = (String)handoff.get('userModeSaveName');

		Map<String, Map<String, Object>> contextBySurfaceAndTarget = new Map<String, Map<String, Object>>();
		Map<String, String> callerBySurfaceAndTarget = new Map<String, String>();
		Set<String> detailKeys = new Set<String>();
		Integer auditCount = 0;
		Integer detailRows = 0;
		Integer rollupRows = 0;
		Boolean isErrorLevelDetailFound = false;

		// Poll until every expected shape persists (PE delivery latency) or budget elapses.
		Long pollStartMs = System.currentTimeMillis();
		Long pollElapsedMs = 0;
		Boolean allLanded = false;
		while(pollElapsedMs < POLL_BUDGET_MS && !allLanded)
		{
			contextBySurfaceAndTarget = new Map<String, Map<String, Object>>();
			callerBySurfaceAndTarget = new Map<String, String>();
			detailKeys = new Set<String>();
			auditCount = 0;
			detailRows = 0;
			rollupRows = 0;
			isErrorLevelDetailFound = false;

			// Long-Text fields like ContextData__c cannot be filtered with SOQL LIKE —
			// pull the window and classify in Apex.
			for(kern__LogEntry__c entry :
			[
					SELECT kern__ContextData__c,
							kern__Fingerprint__c,
							kern__ClassMethod__c
					FROM kern__LogEntry__c
					WHERE LastModifiedDate >= :windowStart
					AND kern__UserId__c = :launchUserId
					ORDER BY LastModifiedDate DESC
					LIMIT 500
			])
			{
				if(String.isBlank(entry.kern__ContextData__c))
				{
					continue;
				}
				Map<String, Object> envelope = (Map<String, Object>)JSON.deserializeUntyped(entry.kern__ContextData__c);
				Map<String, Object> context = (Map<String, Object>)envelope.get('contextData');
				if(context == null || !'BypassEvent'.equals(context.get('category')))
				{
					continue;
				}
				auditCount++;
				Boolean isDetailRow = entry.kern__Fingerprint__c != null
						&& entry.kern__Fingerprint__c.startsWith('detail:bypass:');
				if(isDetailRow)
				{
					detailRows++;
				}
				if(entry.kern__Fingerprint__c != null && entry.kern__Fingerprint__c.startsWith('rollup:bypass:'))
				{
					rollupRows++;
				}
				String target = String.valueOf(context.get('target'));
				// 65h: the launch's ERROR-level bypass, a new detail row for its random target.
				if(isDetailRow && String.isNotBlank(errorLevelTarget) && errorLevelTarget.equals(target)
						&& SURFACE_TRIGGER_OBJECT.equals(context.get('surface')) && ACTION_BYPASS.equals(context.get('action')))
				{
					isErrorLevelDetailFound = true;
				}
				String surface = (String)context.get('surface');
				if(String.isBlank(surface))
				{
					continue;
				}
				String key = surface + '|' + target;
				if(isDetailRow)
				{
					detailKeys.add(key);
				}
				// Iteration is LastModifiedDate DESC — keep the FIRST (newest) context
				// seen per key; an unconditional put would let the OLDEST row in the
				// window win and assert stale context.
				if(!contextBySurfaceAndTarget.containsKey(key))
				{
					contextBySurfaceAndTarget.put(key, context);
					callerBySurfaceAndTarget.put(key, entry.kern__ClassMethod__c);
				}
			}
			Boolean areLowerLevelSavesLanded = true;
			for(String lowerLevelSaveKey : LOWER_LEVEL_SAVE_KEYS)
			{
				areLowerLevelSavesLanded = areLowerLevelSavesLanded && contextBySurfaceAndTarget.containsKey(lowerLevelSaveKey);
			}

			allLanded = contextBySurfaceAndTarget.containsKey('trigger-object|Account')
					&& contextBySurfaceAndTarget.containsKey('validation|object:Account')
					&& contextBySurfaceAndTarget.containsKey('query|system-mode:Account')
					&& contextBySurfaceAndTarget.containsKey('query|sharing:Account')
					&& contextBySurfaceAndTarget.containsKey('dml|system-mode:Account')
					&& (detailRows > 0 || rollupRows > 0)
					&& isErrorLevelDetailFound
					&& areLowerLevelSavesLanded
					&& contextBySurfaceAndTarget.containsKey(BUILDER_SAVE_KEY)
					&& contextBySurfaceAndTarget.containsKey(FACTORY_INSERT_KEY);
			if(allLanded)
			{
				break;
			}

			Long spinUntilMs = System.currentTimeMillis() + POLL_INTERVAL_MS;
			while(System.currentTimeMillis() < spinUntilMs && Limits.getCpuTime() < 8000)
			{
				Math.sqrt(2.0);
			}
			pollElapsedMs = System.currentTimeMillis() - pollStartMs;
			if(Limits.getCpuTime() >= 8000)
			{
				break;
			}
		}

		System.debug('Section 65b: polled ' + pollElapsedMs + 'ms; ' + auditCount + ' bypass audit entries in window'
				+ ' (' + detailRows + ' detail, ' + rollupRows + ' rollup); fresh detail keys: ' + detailKeys);

		// Test 65a: trigger-surface emission landed with its object target — keying on
		// surface|target (not surface alone) so the launch preamble's CLEAR_ALL
		// emissions cannot mask a missing Account-targeted emission.
		if(contextBySurfaceAndTarget.containsKey('trigger-object|Account'))
		{
			System.debug('PASS: 65a — trigger-object surface emission landed (target Account)');
		}
		else
		{
			System.debug('FAIL: 65a — missing trigger-object surface emission for target Account');
		}

		// Test 65b: the system-mode query entry is object-qualified — target names the
		// queried object and the context names the object, so an admin can tell WHICH
		// read ran under the bypass rather than only that "a query somewhere" did.
		// operation=query is asserted only on a fresh detail row (ROLLUP CONTEXT above).
		Map<String, Object> systemModeQuery = contextBySurfaceAndTarget.get('query|system-mode:Account');
		Boolean systemModeQueryLanded = systemModeQuery != null
				&& 'Account'.equals(systemModeQuery.get('object'));
		if(systemModeQueryLanded && detailKeys.contains('query|system-mode:Account'))
		{
			if('query'.equals(systemModeQuery.get('operation')))
			{
				System.debug('PASS: 65b — system-mode query audit is object-qualified (system-mode:Account, operation=query, fresh detail row)');
			}
			else
			{
				System.debug('FAIL: 65b — fresh system-mode query detail row carries wrong operation: ' + systemModeQuery.get('operation'));
			}
		}
		else if(systemModeQueryLanded)
		{
			System.debug('PASS: 65b — system-mode query audit is object-qualified (system-mode:Account; rollup-only window, operation not asserted)');
		}
		else
		{
			System.debug('FAIL: 65b — missing object-qualified system-mode query audit entry');
		}

		// Test 65c: the sharing-bypass query entry carries the object-qualified target + object context
		Map<String, Object> sharingQuery = contextBySurfaceAndTarget.get('query|sharing:Account');
		if(sharingQuery != null && 'Account'.equals(sharingQuery.get('object')))
		{
			System.debug('PASS: 65c — sharing-bypass query audit is object-qualified (sharing:Account)');
		}
		else
		{
			System.debug('FAIL: 65c — missing object-qualified sharing-bypass query audit entry');
		}

		// Test 65d: the system-mode DML entry is object-qualified. The verb + submitted
		// row count (recorded at terminal time, before the DML outcome is known) are
		// asserted only when THIS window landed a fresh detail row for the key — a
		// rollup-only window carries the FIRST occurrence's context, which may belong
		// to an earlier same-fingerprint emission elsewhere in the suite (section 35g).
		Map<String, Object> systemModeDml = contextBySurfaceAndTarget.get('dml|system-mode:Account');
		Boolean systemModeDmlLanded = systemModeDml != null
				&& 'Account'.equals(systemModeDml.get('object'));
		if(systemModeDmlLanded && detailKeys.contains('dml|system-mode:Account'))
		{
			if('insert'.equals(systemModeDml.get('operation'))
					&& '1'.equals(String.valueOf(systemModeDml.get('rowCount'))))
			{
				System.debug('PASS: 65d — system-mode DML audit is object-qualified with verb and submitted row count (insert, 1 row, fresh detail row)');
			}
			else
			{
				System.debug('FAIL: 65d — fresh system-mode DML detail row carries wrong operation context (operation='
						+ systemModeDml.get('operation') + ', rowCount=' + systemModeDml.get('rowCount') + ')');
			}
		}
		else if(systemModeDmlLanded)
		{
			System.debug('PASS: 65d — system-mode DML audit is object-qualified (system-mode:Account; rollup-only window, operation/rowCount not asserted)');
		}
		else
		{
			System.debug('FAIL: 65d — missing object-qualified system-mode DML audit entry');
		}

		// Test 65e: validation-surface emission landed with its object target — same
		// surface|target keying rationale as 65a.
		if(contextBySurfaceAndTarget.containsKey('validation|object:Account'))
		{
			System.debug('PASS: 65e — validation surface emission landed (target object:Account)');
		}
		else
		{
			System.debug('FAIL: 65e — missing validation surface emission for target object:Account');
		}

		// Test 65g: Flood control — bypass audit rides the log-fingerprint grouping, so a
		// novel bypass identity persists as a `detail:bypass:` row and repeats roll up into
		// windowed `rollup:bypass:` counters instead of flooding the log table.
		if(detailRows > 0 || rollupRows > 0)
		{
			System.debug('PASS: 65g — flood control active (' + detailRows + ' detail, ' + rollupRows + ' rollup rows)');
		}
		else
		{
			System.debug('FAIL: 65g — no fingerprinted audit rows; flood control not wired');
		}

		// Test 65i: each of the three lower-level saves wrote a bypass entry, and the entry
		// names the anonymous script, not the fallback. Every package frame carries the
		// namespace, so a fallback caller would mean the script's own frame was missed.
		// A row of this window counts whether it is a fresh detail row or a repeat
		// counted on its rollup row: both carry the caller, which is part of the
		// fingerprint (ROLLUP CONTEXT above).
		List<String> lowerLevelSaveProblems = new List<String>();
		for(String lowerLevelSaveKey : LOWER_LEVEL_SAVE_KEYS)
		{
			String caller = callerBySurfaceAndTarget.get(lowerLevelSaveKey);
			if(!contextBySurfaceAndTarget.containsKey(lowerLevelSaveKey))
			{
				lowerLevelSaveProblems.add(lowerLevelSaveKey + ' missing');
			}
			else if(String.isBlank(caller) || FALLBACK_CALLER.equals(caller))
			{
				lowerLevelSaveProblems.add(lowerLevelSaveKey + ' has the fallback caller ' + caller);
			}
		}
		Map<String, Object> processorEntry = contextBySurfaceAndTarget.get('dml|system-mode');
		if(processorEntry != null && detailKeys.contains('dml|system-mode') && !'insert'.equals(processorEntry.get('operation')))
		{
			lowerLevelSaveProblems.add('dml|system-mode carries operation ' + processorEntry.get('operation'));
		}
		if(lowerLevelSaveProblems.isEmpty())
		{
			System.debug('PASS: 65i — the three lower-level saves each wrote a bypass entry naming the script, not ' + FALLBACK_CALLER);
		}
		else
		{
			System.debug('FAIL: 65i — ' + String.join(lowerLevelSaveProblems, '; '));
		}

		// Test 65h: the org's log level ERROR applies to application logs only. A bypass
		// entry is kept at every level while logging is on, so the launch's bypass of its
		// random target landed as a new detail row.
		if(isErrorLevelDetailFound)
		{
			System.debug('PASS: 65h — the bypass made at log level ERROR was kept (detail:bypass: row, target ' + errorLevelTarget + ')');
		}
		else
		{
			System.debug('FAIL: 65h — no detail:bypass: row for the bypass made at log level ERROR (target ' + errorLevelTarget + ')');
		}

		// Test 65j and 65k: each test builder save from the script wrote its system-mode
		// entry, and the entry names the script (AnonymousBlock), not a builder class.
		// The target counts as a fresh detail row or as a repeat on its rollup row; the
		// operation and row count are read only from a fresh detail row (ROLLUP CONTEXT
		// above). The launch removed what it made, so no product or user with the
		// handoff's names may be left.
		Map<String, String> objectByBuilderKey = new Map<String, String> {BUILDER_SAVE_KEY => 'Product2', FACTORY_INSERT_KEY => 'User'};
		Map<String, String> testByBuilderKey = new Map<String, String> {BUILDER_SAVE_KEY => '65j', FACTORY_INSERT_KEY => '65k'};
		Map<String, Integer> leftoverCountByBuilderKey = new Map<String, Integer>
		{
				BUILDER_SAVE_KEY => String.isBlank(builderProductName) ? -1 : [SELECT COUNT() FROM Product2 WHERE Name = :builderProductName],
				FACTORY_INSERT_KEY => String.isBlank(factoryUsername) ? -1 : [SELECT COUNT() FROM User WHERE Username = :factoryUsername]
		};
		for(String builderKey : objectByBuilderKey.keySet())
		{
			String testName = testByBuilderKey.get(builderKey);
			Map<String, Object> builderEntry = contextBySurfaceAndTarget.get(builderKey);
			String caller = callerBySurfaceAndTarget.get(builderKey);
			Integer leftoverCount = leftoverCountByBuilderKey.get(builderKey);
			List<String> builderProblems = new List<String>();
			if(builderEntry == null)
			{
				builderProblems.add(builderKey + ' missing');
			}
			else
			{
				if(!objectByBuilderKey.get(builderKey).equals(builderEntry.get('object')))
				{
					builderProblems.add(builderKey + ' names the object ' + builderEntry.get('object'));
				}
				if(!ANONYMOUS_CALLER.equals(caller))
				{
					builderProblems.add(builderKey + ' has the caller ' + caller + ', expected ' + ANONYMOUS_CALLER);
				}
				if(detailKeys.contains(builderKey)
						&& !('insert'.equals(builderEntry.get('operation')) && '1'.equals(String.valueOf(builderEntry.get('rowCount')))))
				{
					builderProblems.add(builderKey + ' fresh detail row has operation=' + builderEntry.get('operation')
							+ ', rowCount=' + builderEntry.get('rowCount') + ' (expected insert, 1)');
				}
			}
			if(leftoverCount != 0)
			{
				builderProblems.add(leftoverCount < 0
						? 'the handoff has no name for the record the launch made'
						: leftoverCount + ' record(s) the launch made are still in the org');
			}
			if(builderProblems.isEmpty())
			{
				System.debug('PASS: ' + testName + ' — the test builder save wrote ' + builderKey + ' with the caller ' + ANONYMOUS_CALLER
						+ (detailKeys.contains(builderKey) ? ' (insert, 1 row, fresh detail row)' : ' (rollup-only window, operation/rowCount not asserted)')
						+ '; no record left');
			}
			else
			{
				System.debug('FAIL: ' + testName + ' — ' + String.join(builderProblems, '; '));
			}
		}

		// Test 65l: the level change inside onDMLStarting was refused with the package's
		// IllegalStateException and its message, and the save it was part of saved nothing.
		Integer refusedSaveCount = String.isBlank(refusedSaveName) ? -1 : [SELECT COUNT() FROM Contact WHERE LastName = :refusedSaveName];
		if(REFUSAL_TYPE_NAME.equals(refusedSaveOutcome) && REFUSAL_MESSAGE.equals(refusedSaveMessage) && refusedSaveCount == 0)
		{
			System.debug('PASS: 65l — commitWork threw ' + REFUSAL_TYPE_NAME + ' with its message for the level change inside onDMLStarting,'
					+ ' and no Contact ' + refusedSaveName + ' was saved');
		}
		else
		{
			Boolean isRefusedSaveCleaned = false;
			if(refusedSaveCount > 0)
			{
				delete [SELECT Id FROM Contact WHERE LastName = :refusedSaveName];
				isRefusedSaveCleaned = true;
			}
			System.debug('FAIL: 65l — commitWork ended with: ' + refusedSaveOutcome + ' (expected ' + REFUSAL_TYPE_NAME + '); message: '
					+ refusedSaveMessage + ' (expected ' + REFUSAL_MESSAGE + '); Contacts named ' + refusedSaveName + ': ' + refusedSaveCount
					+ ' (expected 0)' + (isRefusedSaveCleaned ? '; these Contacts were deleted' : ''));
		}

		// Test 65m: the save through the commitWork override ran in user mode. The launch
		// set system mode before it called commitWork, and the override set user mode.
		// Had the save run in system mode, it would have written a system-mode:Opportunity
		// entry in this window, from this user; had it ignored record sharing, a
		// sharing:Opportunity entry. No other release script saves an Opportunity, and
		// the window holds only rows written or counted again since this launch started.
		// The launch deleted the Opportunity.
		// The check waits only for the 65h entry. The launch published it after this
		// save, and the entries arrive in order, so once it is in, an entry from this
		// save would be in too. Other entries (for example 65j and 65k) may be late.
		List<String> userModeSaveProblems = new List<String>();
		for(String forbiddenKey : USER_MODE_SAVE_FORBIDDEN_KEYS)
		{
			if(contextBySurfaceAndTarget.containsKey(forbiddenKey))
			{
				userModeSaveProblems.add(forbiddenKey + ' was written, with the caller ' + callerBySurfaceAndTarget.get(forbiddenKey));
			}
		}
		if(!isErrorLevelDetailFound)
		{
			userModeSaveProblems.add('the 65h entry, published after this save, was not in, so a missing entry proves nothing');
		}
		Integer userModeLeftoverCount = String.isBlank(userModeSaveName) ? -1 : [SELECT COUNT() FROM Opportunity WHERE Name = :userModeSaveName];
		if(userModeLeftoverCount != 0)
		{
			userModeSaveProblems.add(userModeLeftoverCount < 0
					? 'the handoff has no name for the Opportunity the launch made'
					: userModeLeftoverCount + ' Opportunity record(s) named ' + userModeSaveName + ' are still in the org');
		}
		if(userModeSaveProblems.isEmpty())
		{
			System.debug('PASS: 65m — the save through the commitWork override ran in user mode: no ' + String.join(USER_MODE_SAVE_FORBIDDEN_KEYS, ' or ')
					+ ' entry in this window; no Opportunity ' + userModeSaveName + ' left');
		}
		else
		{
			System.debug('FAIL: 65m — ' + String.join(userModeSaveProblems, '; '));
		}
	}
}
catch(Exception scenarioError)
{
	System.debug('FAIL: 65b-verify — ' + scenarioError.getMessage() + '\n' + scenarioError.getStackTraceString());
}

// Cleanup — consume this run's handoff (plus any strays from this user) so
// re-runs read a fresh window. Non-fatal: a cleanup failure must not fail the
// verification result. Scoped to CreatedById so a concurrent run by another
// user keeps its own handoff.
try
{
	List<kern__Foobar__c> residualHandoff =
	[
			SELECT Id
			FROM kern__Foobar__c
			WHERE Name LIKE 'Section65BypassAudit_%'
			AND CreatedById = :UserInfo.getUserId()
			LIMIT 9000
	];
	if(!residualHandoff.isEmpty())
	{
		delete residualHandoff;
		System.debug('Cleanup: deleted ' + residualHandoff.size() + ' Section65BypassAudit_% handoff row(s)');
	}
}
catch(Exception cleanupError)
{
	System.debug('65b cleanup warning: ' + cleanupError.getMessage());
}

System.debug('Section 65b (verify): complete');
