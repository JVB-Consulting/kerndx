// SPDX-License-Identifier: Apache-2.0
jest.mock('child_process', () => ({
	exec: jest.fn(), execSync: jest.fn()
}));

// run-phase2 imports NamedOrgNotFoundError + isNamedOrgNotFoundError from
// cmdt-deployer for the pre-flight check. The mock must export both so
// module load doesn't break. jest.mock() is hoisted above import statements
// so the fake class is defined inline.
jest.mock('../../release-testing/runner/cmdt-deployer', () =>
{
	class FakeNamedOrgNotFoundError extends Error
	{
		constructor(orgAlias, originalMessage)
		{
			super(`NamedOrgNotFoundError ${orgAlias}: ${originalMessage}`);
			this.name = 'NamedOrgNotFoundError';
			this.orgAlias = orgAlias;
		}
	}

	return {
		deployCmdtState: jest.fn(),
		deployMetadataDir: jest.fn(),
		deleteCmdtRecords: jest.fn(),
		isNamedOrgNotFoundError: jest.fn(() => false),
		NamedOrgNotFoundError: FakeNamedOrgNotFoundError
	};
});

// The one query run-phase2 makes through the journeys' helper: which namespace the org gives the package.
jest.mock('../e2e/helpers/sf-namespace', () => ({namespacePrefix: jest.fn()}));

const fs = require('fs');
const path = require('path');
const {authFolderName} = require('../e2e/helpers/auth-paths');
const {exec, execSync} = require('child_process');
const {deployMetadataDir, deployCmdtState, deleteCmdtRecords, NamedOrgNotFoundError} = require('../runner/cmdt-deployer');
const {namespacePrefix} = require('../e2e/helpers/sf-namespace');
const {getSubscriberOrgAlias} = require('../runner/subscriber-config');
const {ReleaseTargetError} = require('../runner/release-target');

const {
	INDEPENDENT_SCRIPTS,
	MAX_CONCURRENT,
	BACKGROUND_WORK_WAIT_MILLISECONDS,
	runScript,
	runBatch,
	runSection27,
	runSection31,
	runSection55,
	runSection60,
	runSection63,
	runSection76,
	runSection67,
	runSection90,
	runSection68,
	runSection69,
	runSection70,
	runSection71,
	runSection72,
	runSection75,
	runSection75c,
	runSection79c,
	runSection66,
	runSection65,
	runSection77,
	runOrchestratedSection,
	ORCHESTRATED_SECTIONS,
	runScanner,
	preflightAuditBackdating,
	preflightPackageInstalled,
	reportFailure,
	main
} = require('../runner/run-phase2');

// The two-script batch several runBatch tests drive: one section each, one assertion each.
const TWO_PASSING_SCRIPTS = [
	{section: 1, file: 'test-1.apex', expected: 1},
	{section: 2, file: 'test-2.apex', expected: 1}
];

// Answers each `sf apex run` call in turn with `count` PASS lines, so a section's aggregate score and its fixture
// deploy sequence can be asserted. `marker` only has to make one section's debug lines recognisable in a failure.
function mockPassCounts(passCounts, marker)
{
	const outputs = passCounts.map((count, scriptIndex) => Array.from({length: count}, (_, i) => `USER_DEBUG [5]|DEBUG|${marker}${scriptIndex}${i} PASS: scenario`).join('\n'));
	exec.mockImplementation((cmd, opts, callback) =>
	{
		callback(null, outputs.shift() || '');
	});
}

// Answers each `sf apex run` call in turn with the next raw output given, and with nothing once they run out.
function mockSequentialOutputs(outputs)
{
	const queue = [...outputs];
	exec.mockImplementation((cmd, opts, callback) =>
	{
		callback(null, queue.shift() || '');
	});
}

// Answers per script FILE rather than per call, so a section can be made to fail on its first attempt and pass on
// the serial retry. Each file keeps its own attempt counter, and the last output given stands for every later attempt.
function mockPerScriptAttempts(attemptOutputsByFile)
{
	const attemptCounts = {};
	exec.mockImplementation((cmd, opts, callback) =>
	{
		const file = Object.keys(attemptOutputsByFile).find(f => cmd.includes(f));
		const attempt = attemptCounts[file] || 0;
		attemptCounts[file] = attempt + 1;
		const outputs = attemptOutputsByFile[file];
		callback(null, outputs[Math.min(attempt, outputs.length - 1)]);
	});
}

// Builds the raw output of one script: `count` PASS lines, each carrying the marker that says which attempt of a
// section produced them, so a first attempt and its retry are told apart in what a test asserts.
function passLines(count, marker)
{
	return Array.from({length: count}, (_, i) => `USER_DEBUG [5]|DEBUG|o${i} PASS: ${marker}`).join('\n');
}

// Every section that waits for the platform shares this setup: the wait fires at once so the unit test stays fast,
// and the real timer is put back afterwards. Called from inside a describe, it registers that block's hooks.
function fireEveryWaitImmediately()
{
	beforeEach(() =>
	{
		jest.clearAllMocks();
		jest.spyOn(global, 'setTimeout').mockImplementation((fn) =>
		{
			fn();
			return 0;
		});
	});

	afterEach(() =>
	{
		global.setTimeout.mockRestore();
	});
}

describe('INDEPENDENT_SCRIPTS', () =>
{
	it('should contain 41 scripts', () =>
	{
		expect(INDEPENDENT_SCRIPTS).toHaveLength(41);
	});

	it('should have unique section numbers', () =>
	{
		const sections = INDEPENDENT_SCRIPTS.map(s => s.section);
		expect(new Set(sections).size).toBe(sections.length);
	});

	it('should not include sections 3, 11, 18, 22, 27, 65', () =>
	{
		const sections = INDEPENDENT_SCRIPTS.map(s => s.section);
		expect(sections).not.toContain(3);
		expect(sections).not.toContain(11);
		expect(sections).not.toContain(18);
		expect(sections).not.toContain(22);
		expect(sections).not.toContain(27);
		// 31, 55, 60 and 63 run inside a MockAllAPIs window (runMockedOutboundSection): outside a unit test a registered
		// answer stands in for a callout only while the flag is on, and the flag must not be on for the parallel pool.
		expect(sections).not.toContain(31);
		expect(sections).not.toContain(55);
		expect(sections).not.toContain(60);
		expect(sections).not.toContain(63);
		// 65 moved to the orchestrated launch + verify split (runSection65) — the
		// audit trail persists asynchronously, so the single-transaction parallel
		// slot raced platform-event delivery and flaked inside the suite.
		expect(sections).not.toContain(65);
	});

	it.each([
		[
			1,
			6
		],
		[
			9,
			7
		],
		[
			15,
			13
		],
		[
			85,
			1
		]
	])('should expect section %i to prove %i assertions', (section, expected) =>
	{
		expect(INDEPENDENT_SCRIPTS.find(s => s.section === section).expected).toBe(expected);
	});

	it('should have valid file names matching section numbers', () =>
	{
		for(const script of INDEPENDENT_SCRIPTS)
		{
			expect(script.file).toContain(`section-${script.section}-`);
			expect(script.file).toMatch(/\.apex$/);
		}
	});
});

describe('MAX_CONCURRENT', () =>
{
	it('should be 5', () =>
	{
		expect(MAX_CONCURRENT).toBe(5);
	});
});

describe('preflightAuditBackdating', () =>
{
	it('resolves when the probe reports PASS', async() =>
	{
		exec.mockImplementation((cmd, opts, callback) =>
		{
			callback(null, 'USER_DEBUG [9]|DEBUG|preflight PASS: audit-field back-dating enabled');
		});

		await expect(preflightAuditBackdating()).resolves.toBeUndefined();
	});

	it('throws the Phase 1.4 remediation when the probe reports FAIL', async() =>
	{
		exec.mockImplementation((cmd, opts, callback) =>
		{
			callback(null, 'USER_DEBUG [12]|DEBUG|preflight FAIL: audit-field back-dating NOT enabled');
		});

		await expect(preflightAuditBackdating()).rejects.toThrow(/step1-security-settings[\s\S]*KernE2EAuditFieldAccess/);
	});

	it('throws when the probe produces no verdict at all (compile-failure shape)', async() =>
	{
		exec.mockImplementation((cmd, opts, callback) =>
		{
			callback(new Error('exit 1'), 'Error (executeCompileFailure): Field is not writeable');
		});

		await expect(preflightAuditBackdating()).rejects.toThrow(/back-dating/);
	});
});

describe('preflightPackageInstalled', () =>
{
	let writeSpy;

	beforeEach(() =>
	{
		jest.clearAllMocks();
		writeSpy = jest.spyOn(fs, 'writeFileSync').mockImplementation(() => undefined);
		jest.spyOn(console, 'log').mockImplementation(() => undefined);
	});

	afterEach(() =>
	{
		writeSpy.mockRestore();
		console.log.mockRestore();
	});

	it('lets phase 2 go on against an org that has the package installed', () =>
	{
		namespacePrefix.mockReturnValue('kern__');

		expect(() => preflightPackageInstalled()).not.toThrow();
	});

	it('stops phase 2 against an org without the package, naming the org it was pointed at', () =>
	{
		namespacePrefix.mockReturnValue('');

		expect(() => preflightPackageInstalled()).toThrow(ReleaseTargetError);
		expect(() => preflightPackageInstalled()).toThrow(`"${getSubscriberOrgAlias()}"`);
	});

	it('stops phase 2 with a message, not a stack trace, when the org cannot be asked at all', () =>
	{
		namespacePrefix.mockImplementation(() =>
		{
			throw Object.assign(new Error('Command failed: sf data query'), {status: 1, stdout: ''});
		});

		expect(() => preflightPackageInstalled()).toThrow(ReleaseTargetError);
	});

	it('stops the whole run before anything is run in the org, deployed to it, or written to the recorded results', async() =>
	{
		execSync.mockReturnValue('{}');
		namespacePrefix.mockReturnValue('');

		await expect(main()).rejects.toThrow(ReleaseTargetError);

		expect(exec).not.toHaveBeenCalled();
		expect(deployCmdtState).not.toHaveBeenCalled();
		expect(writeSpy).not.toHaveBeenCalled();
	});
});

describe('reportFailure', () =>
{
	beforeEach(() =>
	{
		jest.clearAllMocks();
		jest.spyOn(console, 'error').mockImplementation(() => undefined);
		jest.spyOn(process, 'exit').mockImplementation(() => undefined);
	});

	afterEach(() =>
	{
		console.error.mockRestore();
		process.exit.mockRestore();
	});

	it.each([
		[
			'an org without the package',
			new ReleaseTargetError('which org, why, and what to change')
		],
		[
			'an alias the command line does not know',
			new NamedOrgNotFoundError('MyMistypedOrg', 'which org, why, and what to change')
		]
	])('prints the refusal of %s as its message alone, with no stack trace, and ends the run as failed', (description, refusal) =>
	{
		reportFailure(refusal);

		expect(console.error).toHaveBeenCalledWith(refusal.message);
		expect(console.error).not.toHaveBeenCalledWith('Phase 2 failed:', expect.anything());
		expect(process.exit).toHaveBeenCalledWith(1);
	});

	it('prints any other failure whole, so its stack trace is kept, and ends the run as failed', () =>
	{
		const failure = new Error('something nobody planned for');

		reportFailure(failure);

		expect(console.error).toHaveBeenCalledWith('Phase 2 failed:', failure);
		expect(process.exit).toHaveBeenCalledWith(1);
	});
});

describe('runScript', () =>
{
	it('should resolve with parsed PASS/FAIL counts', async() =>
	{
		exec.mockImplementation((cmd, opts, callback) =>
		{
			callback(null, [
				'USER_DEBUG [5]|DEBUG|1a PASS: works',
				'USER_DEBUG [10]|DEBUG|1b PASS: also works'
			].join('\n'));
		});

		const result = await runScript('/path/to/script.apex');
		expect(result.pass).toBe(2);
		expect(result.fail).toBe(0);
		expect(result.total).toBe(2);
	});

	it('should handle failures gracefully', async() =>
	{
		exec.mockImplementation((cmd, opts, callback) =>
		{
			callback(new Error('timeout'), 'USER_DEBUG [5]|DEBUG|1a FAIL: broken');
		});

		const result = await runScript('/path/to/script.apex');
		expect(result.fail).toBe(1);
		expect(result.error).toBeDefined();
	});

	it('should not count BYPASS audit lines as PASS (bypass-audit regression test)', async() =>
	{
		exec.mockImplementation((cmd, opts, callback) =>
		{
			callback(null, [
				'USER_DEBUG [5]|DEBUG|1a PASS: works',
				'USER_DEBUG [10]|DEBUG|  Log: [WARN] kern.TRG_Base.bypass — Trigger bypass audit: BYPASS OBJECT_NAME "Account"',
				'USER_DEBUG [15]|DEBUG|  Log: [WARN] kern.TRG_Base.bypass — Trigger bypass audit: BYPASS ACTION_NAME "TRG_SetFoobarDefaults"'
			].join('\n'));
		});

		const result = await runScript('/path/to/script.apex');
		expect(result.pass).toBe(1);
		expect(result.fail).toBe(0);
	});

	it('should handle empty output', async() =>
	{
		exec.mockImplementation((cmd, opts, callback) =>
		{
			callback(null, '');
		});

		const result = await runScript('/path/to/script.apex');
		expect(result.pass).toBe(0);
		expect(result.fail).toBe(0);
	});
});

describe('runSection76', () =>
{
	beforeEach(() =>
	{
		jest.clearAllMocks();
	});

	it('should deploy the advisor bundles in round-trip order and aggregate 14 passes', async() =>
	{
		mockPassCounts([
			3,
			3,
			3,
			2,
			3
		], '76');

		const results = await runSection76();

		expect(results['section-76'].result).toBe('PASS');
		expect(results['section-76'].score).toBe('14/14');
		expect(deployMetadataDir).toHaveBeenCalledTimes(4);
		expect(deployMetadataDir).toHaveBeenNthCalledWith(1, expect.stringContaining('masking-advisor-bundles'));
		expect(deployMetadataDir.mock.calls[0][0].endsWith('create')).toBe(true);
		expect(deployMetadataDir.mock.calls[1][0].endsWith('disable')).toBe(true);
		expect(deployMetadataDir.mock.calls[2][0].endsWith('reenable')).toBe(true);
		expect(deployMetadataDir.mock.calls[3][0].endsWith('disable')).toBe(true);
	});

	it('should mark FAIL when a verify script under-passes', async() =>
	{
		mockPassCounts([
			3,
			2,
			3,
			2,
			3
		], '76');

		const results = await runSection76();

		expect(results['section-76'].result).toBe('FAIL');
		expect(results['section-76'].score).toBe('13/14');
	});

	it('should mark FAIL when any script reports a failure even at full pass count', async() =>
	{
		const outputs = [
			Array.from({length: 3}, (_, i) => `USER_DEBUG [5]|DEBUG|76a${i} PASS: scenario`).join('\n'),
			[
				'USER_DEBUG [5]|DEBUG|76d PASS: scenario',
				'USER_DEBUG [5]|DEBUG|76e PASS: scenario',
				'USER_DEBUG [5]|DEBUG|76j PASS: scenario',
				'USER_DEBUG [9]|DEBUG|76x FAIL: broken'
			].join('\n'),
			Array.from({length: 3}, (_, i) => `USER_DEBUG [5]|DEBUG|76f${i} PASS: scenario`).join('\n'),
			Array.from({length: 2}, (_, i) => `USER_DEBUG [5]|DEBUG|76h${i} PASS: scenario`).join('\n'),
			Array.from({length: 3}, (_, i) => `USER_DEBUG [5]|DEBUG|76g${i} PASS: scenario`).join('\n')
		];
		exec.mockImplementation((cmd, opts, callback) =>
		{
			callback(null, outputs.shift() || '');
		});

		const results = await runSection76();

		expect(results['section-76'].result).toBe('FAIL');
	});
});

describe('post-trigger action sections (67-70)', () =>
{
	// Each handler is a serial CMDT-state-fixture section: deploy a fixture, run the
	// script(s), restore postaction-disabled. The mock returns N PASS lines per script
	// call (in order) so the aggregate score and the fixture deploy sequence can be asserted.
	beforeEach(() =>
	{
		jest.clearAllMocks();
	});

	it('section 67 deploys postaction-enabled, restores disabled, and aggregates 6 passes', async() =>
	{
		mockPassCounts([6], 'p');

		const results = await runSection67();

		expect(results['section-67'].result).toBe('PASS');
		expect(results['section-67'].score).toBe('6/6');
		expect(deployCmdtState).toHaveBeenCalledTimes(2);
		expect(deployCmdtState).toHaveBeenNthCalledWith(1, 'postaction-enabled');
		expect(deployCmdtState).toHaveBeenNthCalledWith(2, 'postaction-disabled');
	});

	it('section 67 marks FAIL when the script under-passes', async() =>
	{
		mockPassCounts([5], 'p');

		const results = await runSection67();

		expect(results['section-67'].result).toBe('FAIL');
		expect(results['section-67'].score).toBe('5/6');
	});

	it('section 68 cycles the flag off then on and aggregates 2 passes', async() =>
	{
		mockPassCounts([
			1,
			1
		], 'p');

		const results = await runSection68();

		expect(results['section-68'].result).toBe('PASS');
		expect(results['section-68'].score).toBe('2/2');
		expect(deployCmdtState).toHaveBeenCalledTimes(3);
		expect(deployCmdtState).toHaveBeenNthCalledWith(1, 'postaction-disabled');
		expect(deployCmdtState).toHaveBeenNthCalledWith(2, 'postaction-enabled');
		expect(deployCmdtState).toHaveBeenNthCalledWith(3, 'postaction-disabled');
	});

	it('section 69 deploys dml-active, restores disabled, and aggregates 2 passes', async() =>
	{
		mockPassCounts([2], 'p');

		const results = await runSection69();

		expect(results['section-69'].result).toBe('PASS');
		expect(results['section-69'].score).toBe('2/2');
		expect(deployCmdtState).toHaveBeenCalledTimes(2);
		expect(deployCmdtState).toHaveBeenNthCalledWith(1, 'dml-active');
		expect(deployCmdtState).toHaveBeenNthCalledWith(2, 'postaction-disabled');
	});

	it('section 70 cycles LogAndContinue then BlockDml and aggregates 4 passes', async() =>
	{
		mockPassCounts([
			2,
			2
		], 'p');

		const results = await runSection70();

		expect(results['section-70'].result).toBe('PASS');
		expect(results['section-70'].score).toBe('4/4');
		expect(deployCmdtState).toHaveBeenCalledTimes(3);
		expect(deployCmdtState).toHaveBeenNthCalledWith(1, 'failing-logandcontinue');
		expect(deployCmdtState).toHaveBeenNthCalledWith(2, 'failing-blockdml');
		expect(deployCmdtState).toHaveBeenNthCalledWith(3, 'postaction-disabled');
	});

	it('section 70 marks FAIL when a script reports a failure even at full pass count', async() =>
	{
		const outputs = [
			Array.from({length: 2}, (_, i) => `USER_DEBUG [5]|DEBUG|70a${i} PASS: scenario`).join('\n'),
			[
				'USER_DEBUG [5]|DEBUG|70c PASS: scenario',
				'USER_DEBUG [5]|DEBUG|70d PASS: scenario',
				'USER_DEBUG [9]|DEBUG|70x FAIL: broken'
			].join('\n')
		];
		exec.mockImplementation((cmd, opts, callback) =>
		{
			callback(null, outputs.shift() || '');
		});

		const results = await runSection70();

		expect(results['section-70'].result).toBe('FAIL');
	});
});

describe('trigger action rows on a framework object (90)', () =>
{
	// Section 90 turns its feature flag on through a fixture, runs one script, and puts the off state back.
	beforeEach(() =>
	{
		jest.clearAllMocks();
	});

	it('section 90 turns the flag on, puts it off again, and counts 6 passes', async() =>
	{
		mockPassCounts([6], 'f');

		const results = await runSection90();

		expect(results['section-90'].result).toBe('PASS');
		expect(results['section-90'].score).toBe('6/6');
		expect(deployCmdtState).toHaveBeenCalledTimes(2);
		expect(deployCmdtState).toHaveBeenNthCalledWith(1, 'framework-object-events-enabled');
		expect(deployCmdtState).toHaveBeenNthCalledWith(2, 'framework-object-events-disabled');
		expect(exec.mock.calls[0][0]).toContain('section-90-framework-object-trigger-events.apex');
	});

	it('section 90 fails when a check prints a failure, even with all 6 passes', async() =>
	{
		mockSequentialOutputs([
			[
				passLines(6, 'f'),
				'USER_DEBUG [9]|DEBUG|90f FAIL: the framework\'s own action'
			].join('\n')
		]);

		const results = await runSection90();

		expect(results['section-90'].result).toBe('FAIL');
		expect(results['section-90'].score).toBe('6/6');
		expect(deployCmdtState).toHaveBeenNthCalledWith(2, 'framework-object-events-disabled');
	});

	it('section 90 fails when fewer than 6 checks pass', async() =>
	{
		mockPassCounts([5], 'f');

		const results = await runSection90();

		expect(results['section-90'].result).toBe('FAIL');
		expect(results['section-90'].score).toBe('5/6');
	});

	it('ships its flag off in the subscriber metadata and in the fixture that puts it back, and on only in the fixture that turns it on', () =>
	{
		const flagFile = 'kern__FeatureFlag.EnableFrameworkObjectEventsReleaseTest.md-meta.xml';
		const releaseTestingRoot = path.join(__dirname, '..');
		const readFlag = (folder) => fs.readFileSync(path.join(releaseTestingRoot, folder, flagFile), 'utf8');
		const enabledByDefault = /<field>kern__IsEnabledByDefault__c<\/field>\s*<value xsi:type="xsd:boolean">(true|false)<\/value>/;

		expect(readFlag('subscriber/customMetadata').match(enabledByDefault)[1]).toBe('false');
		expect(readFlag('e2e/fixtures/cmdt-states/framework-object-events-disabled').match(enabledByDefault)[1]).toBe('false');
		expect(readFlag('e2e/fixtures/cmdt-states/framework-object-events-enabled').match(enabledByDefault)[1]).toBe('true');
	});

	it('hangs its rows on the subscriber\'s own public API Issue setting, with masking left on, because the framework\'s settings are protected', () =>
	{
		const metadataFolder = path.join(__dirname, '..', 'subscriber', 'customMetadata');
		const readRecord = (fileName) => fs.readFileSync(path.join(metadataFolder, fileName), 'utf8');
		const fieldValue = (record, field) => record.match(new RegExp(`<field>${field}</field>\\s*<value[^>]*>([^<]*)</value>`))[1];
		const setting = readRecord('kern__TriggerSetting.ReleaseTestApiIssue.md-meta.xml');

		expect(setting).toContain('<protected>false</protected>');
		expect(fieldValue(setting, 'kern__SObjectType__c')).toBe('kern__ApiIssue__c');
		expect(fieldValue(setting, 'kern__ApplyMasking__c')).toBe('true');
		expect(fieldValue(setting, 'kern__BypassExecution__c')).toBe('false');
		expect(fieldValue(readRecord('kern__TriggerAction.RecordApiIssueAfterInsert.md-meta.xml'), 'kern__TriggerSetting__c')).toBe('ReleaseTestApiIssue');
		expect(fieldValue(readRecord('kern__PostTriggerAction.TST_PostActionRecorderApiIssue.md-meta.xml'), 'kern__TriggerSetting__c')).toBe('ReleaseTestApiIssue');
	});
});

describe('MockAllAPIs-window sections (31, 55, 60, 63)', () =>
{
	// Each section deploys mock-all-apis-enabled, runs its script, restores mock-all-apis-disabled, waits for the log
	// entries to land and runs its cleanup script. The wait is stubbed to fire at once; the mock returns N PASS lines per
	// script call (section then cleanup), so the score and the fixture deploy sequence can be asserted.
	fireEveryWaitImmediately();

	it.each([
		[31, runSection31, 9],
		[55, runSection55, 10],
		[60, runSection60, 5],
		[63, runSection63, 7]
	])('section %i turns MockAllAPIs on, restores it off, runs its cleanup and passes', async(section, run, expected) =>
	{
		mockPassCounts([expected, 1], 'm');

		const results = await run();

		expect(results[`section-${section}`].result).toBe('PASS');
		expect(results[`section-${section}`].score).toBe(`${expected + 1}/${expected + 1}`);
		expect(deployCmdtState).toHaveBeenCalledTimes(2);
		expect(deployCmdtState).toHaveBeenNthCalledWith(1, 'mock-all-apis-enabled');
		expect(deployCmdtState).toHaveBeenNthCalledWith(2, 'mock-all-apis-disabled');
		expect(exec.mock.calls[1][0]).toContain('-cleanup.apex');
	});

	it('marks FAIL when the cleanup finds rows left behind', async() =>
	{
		mockPassCounts([9, 0], 'm');

		const results = await runSection31();

		expect(results['section-31'].result).toBe('FAIL');
		expect(results['section-31'].score).toBe('9/10');
	});

	it('fails a section that otherwise scores full when its cleanup prints a FAIL line', async() =>
	{
		const sectionOutput = Array.from({length: 7}, (_, index) => `USER_DEBUG [5]|DEBUG|63${index} PASS: scenario`).join('\n');
		const cleanupOutput = 'USER_DEBUG [26]|DEBUG|63-cleanup PASS: deleted the rows\n'
				+ 'USER_DEBUG [33]|DEBUG|63-cleanup FAIL: left behind: 2 log entries, 0 issues, 0 calls';
		mockSequentialOutputs([sectionOutput, cleanupOutput]);

		const results = await runSection63();

		expect(results['section-63'].score).toBe('8/8');
		expect(results['section-63'].result).toBe('FAIL');
	});

	it('restores mock-all-apis-disabled even when the section script throws', async() =>
	{
		exec.mockImplementation(() =>
		{
			throw new Error('sf apex run failed');
		});

		await expect(runSection55()).rejects.toThrow('sf apex run failed');
		expect(deployCmdtState).toHaveBeenLastCalledWith('mock-all-apis-disabled');
	});

	it('names the fixture to deploy by hand when MockAllAPIs cannot be turned off', async() =>
	{
		mockPassCounts([7, 1], 'm');
		deployCmdtState.mockResolvedValueOnce(undefined).mockRejectedValueOnce(new Error('deploy refused'));
		const errorOutput = jest.spyOn(console, 'error').mockImplementation(() =>
		{
		});

		await expect(runSection63()).rejects.toThrow('deploy refused');
		expect(errorOutput).toHaveBeenCalledWith(expect.stringContaining('cmdt-states/mock-all-apis-disabled'));
		errorOutput.mockRestore();
	});
});

describe('mock selection section (27)', () =>
{
	// Section 27 turns API mocking on for its script and must turn it off again, or every later section on the org
	// gets canned answers. The script call is mocked: N PASS lines, or a throw. A failed `sf apex run` does not throw
	// (the run is read from its output); only a command that cannot start does.
	beforeEach(() =>
	{
		jest.clearAllMocks();
	});

	it('turns mocking on, runs its script, turns mocking off and passes', async() =>
	{
		mockPassCounts([8], 's');

		const results = await runSection27();

		expect(results['section-27'].result).toBe('PASS');
		expect(results['section-27'].score).toBe('8/8');
		expect(deployCmdtState).toHaveBeenCalledTimes(2);
		expect(deployCmdtState).toHaveBeenNthCalledWith(1, 'section27-mock-enabled');
		expect(deployCmdtState).toHaveBeenNthCalledWith(2, 'section27-mock-disabled');
	});

	it('turns mocking off and passes the error on when the script throws', async() =>
	{
		exec.mockImplementation(() =>
		{
			throw new Error('sf apex run failed');
		});

		await expect(runSection27()).rejects.toThrow('sf apex run failed');
		expect(deployCmdtState).toHaveBeenCalledTimes(2);
		expect(deployCmdtState).toHaveBeenLastCalledWith('section27-mock-disabled');
	});

	it('logs a failed switch-off and keeps the script error when both fail', async() =>
	{
		const errorOutput = jest.spyOn(console, 'error').mockImplementation(() => {});
		exec.mockImplementation(() =>
		{
			throw new Error('sf apex run failed');
		});
		deployCmdtState.mockResolvedValueOnce(undefined).mockRejectedValueOnce(new Error('switch-off refused'));

		await expect(runSection27()).rejects.toThrow('sf apex run failed');
		expect(errorOutput).toHaveBeenCalledWith(expect.stringContaining('switch-off refused'));
		errorOutput.mockRestore();
	});

	it('fails the section when only the switch-off fails', async() =>
	{
		const errorOutput = jest.spyOn(console, 'error').mockImplementation(() => {});
		mockPassCounts([8], 's');
		deployCmdtState.mockResolvedValueOnce(undefined).mockRejectedValueOnce(new Error('switch-off refused'));

		await expect(runSection27()).rejects.toThrow('switch-off refused');
		expect(errorOutput).toHaveBeenCalledWith(expect.stringContaining('cmdt-states/section27-mock-disabled'));
		errorOutput.mockRestore();
	});

	it('still turns mocking off when the switch-on fails part way', async() =>
	{
		deployCmdtState.mockRejectedValueOnce(new Error('switch-on half applied'));

		await expect(runSection27()).rejects.toThrow('switch-on half applied');
		expect(deployCmdtState).toHaveBeenCalledTimes(2);
		expect(deployCmdtState).toHaveBeenLastCalledWith('section27-mock-disabled');
	});
});

describe('CDC change-event sections (71-72)', () =>
{
	// Each handler is a launch + verify section gated behind a CMDT fixture: deploy the fixture,
	// run the launch script, wait for asynchronous change-event delivery, run the verify script,
	// then restore the dormant fixture. The 30s delivery wait is stubbed to fire immediately so
	// the unit test stays fast. The mock returns N PASS lines per script call (launch then verify),
	// so the aggregate score and the fixture deploy sequence can be asserted.
	fireEveryWaitImmediately();

	it('section 71 deploys cdc-header-enabled, restores disabled, and aggregates 3 passes', async() =>
	{
		mockPassCounts([
			1,
			2
		], 'c');

		const results = await runSection71();

		expect(results['section-71'].result).toBe('PASS');
		expect(results['section-71'].score).toBe('3/3');
		expect(deployCmdtState).toHaveBeenCalledTimes(2);
		expect(deployCmdtState).toHaveBeenNthCalledWith(1, 'cdc-header-enabled');
		expect(deployCmdtState).toHaveBeenNthCalledWith(2, 'cdc-header-disabled');
	});

	it('section 71 marks FAIL when the verify under-passes', async() =>
	{
		mockPassCounts([
			1,
			1
		], 'c');

		const results = await runSection71();

		expect(results['section-71'].result).toBe('FAIL');
		expect(results['section-71'].score).toBe('2/3');
	});

	it('section 72 deploys cdc-blockdml-degrade-active, restores disabled, and aggregates 4 passes', async() =>
	{
		mockPassCounts([
			1,
			3
		], 'c');

		const results = await runSection72();

		expect(results['section-72'].result).toBe('PASS');
		expect(results['section-72'].score).toBe('4/4');
		expect(deployCmdtState).toHaveBeenCalledTimes(2);
		expect(deployCmdtState).toHaveBeenNthCalledWith(1, 'cdc-blockdml-degrade-active');
		expect(deployCmdtState).toHaveBeenNthCalledWith(2, 'cdc-header-disabled');
	});

	it('section 72 marks FAIL when a script reports a failure even at full pass count', async() =>
	{
		const outputs = [
			'USER_DEBUG [5]|DEBUG|72a PASS: scenario',
			[
				'USER_DEBUG [5]|DEBUG|72b PASS: scenario',
				'USER_DEBUG [5]|DEBUG|72c PASS: scenario',
				'USER_DEBUG [5]|DEBUG|72d PASS: scenario',
				'USER_DEBUG [9]|DEBUG|72x FAIL: broken'
			].join('\n')
		];
		exec.mockImplementation((cmd, opts, callback) =>
		{
			callback(null, outputs.shift() || '');
		});

		const results = await runSection72();

		expect(results['section-72'].result).toBe('FAIL');
	});
});

describe('queueable unhandled-exception section (75)', () =>
{
	// A launch + verify section with NO CMDT fixture: run the launch script, wait for the queueable to
	// run and fail, then run the verify script that asserts the surfaced Failed AsyncApexJob. The 30s
	// wait is stubbed to fire immediately so the unit test stays fast. The mock returns N PASS lines per
	// script call (launch then verify), so the aggregate score can be asserted and the absence of any
	// fixture deploy confirmed.
	fireEveryWaitImmediately();

	it('section 75 aggregates 4 passes from launch + verify and deploys no fixture', async() =>
	{
		// The verify proves three things: the job is Failed, it keeps the exception's message, and the framework's
		// finalizer wrote one ERROR log entry for it.
		mockPassCounts([
			1,
			3
		], 'q');

		const results = await runSection75();

		expect(results['section-75'].result).toBe('PASS');
		expect(results['section-75'].score).toBe('4/4');
		expect(deployCmdtState).not.toHaveBeenCalled();
	});

	it('section 75 marks FAIL when the verify under-passes', async() =>
	{
		mockPassCounts([
			1,
			2
		], 'q');

		const results = await runSection75();

		expect(results['section-75'].result).toBe('FAIL');
		expect(results['section-75'].score).toBe('3/4');
	});

	it('section 75 marks FAIL when a script reports a failure even at full pass count', async() =>
	{
		const outputs = [
			'USER_DEBUG [5]|DEBUG|75a PASS: scenario',
			[
				'USER_DEBUG [5]|DEBUG|75b PASS: scenario',
				'USER_DEBUG [9]|DEBUG|75x FAIL: broken'
			].join('\n')
		];
		exec.mockImplementation((cmd, opts, callback) =>
		{
			callback(null, outputs.shift() || '');
		});

		const results = await runSection75();

		expect(results['section-75'].result).toBe('FAIL');
	});
});

describe('batch failure listener section (75c)', () =>
{
	// A launch and a verify with no fixture: 75c starts two batch jobs (one that throws, one the job launcher sizes
	// from its setting), and 75d reads their results a minute later, after both jobs and the log events have landed.
	fireEveryWaitImmediately();

	it('runs 75c, waits 60 seconds, runs 75d, and aggregates 6 passes', async() =>
	{
		mockPassCounts([
			2,
			4
		], 'b');

		const results = await runSection75c();

		expect(results['section-75c'].result).toBe('PASS');
		expect(results['section-75c'].score).toBe('6/6');
		expect(exec.mock.calls[0][0]).toContain('section-75c-batch-failure-listener.apex');
		expect(exec.mock.calls[1][0]).toContain('section-75d-batch-failure-listener-verify.apex');
		expect(global.setTimeout).toHaveBeenCalledWith(expect.any(Function), 60_000);
		expect(deployCmdtState).not.toHaveBeenCalled();
	});

	it('marks FAIL when the verify under-passes', async() =>
	{
		mockPassCounts([
			2,
			3
		], 'b');

		const results = await runSection75c();

		expect(results['section-75c'].result).toBe('FAIL');
		expect(results['section-75c'].score).toBe('5/6');
	});

	it('marks FAIL when a script prints a FAIL line even at the full pass count', async() =>
	{
		mockSequentialOutputs([
			passLines(2, 'launch'),
			passLines(4, 'verify') + '\nUSER_DEBUG [9]|DEBUG|75d-size-job FAIL: broken'
		]);

		const results = await runSection75c();

		expect(results['section-75c'].result).toBe('FAIL');
	});
});

describe('watchdog started-step section (79c)', () =>
{
	// A launch and a verify with no fixture: 79c seeds a stuck chain whose current step has started and schedules a
	// one-off watchdog on the next minute; 79d runs after the same 100-second wait as section 79.
	fireEveryWaitImmediately();

	it('runs 79c, waits 100 seconds, runs 79d, and aggregates 3 passes', async() =>
	{
		mockPassCounts([
			2,
			1
		], 'w');

		const results = await runSection79c();

		expect(results['section-79c'].result).toBe('PASS');
		expect(results['section-79c'].score).toBe('3/3');
		expect(exec.mock.calls[0][0]).toContain('section-79c-watchdog-started-step.apex');
		expect(exec.mock.calls[1][0]).toContain('section-79d-watchdog-started-step-verify.apex');
		expect(global.setTimeout).toHaveBeenCalledWith(expect.any(Function), 100_000);
	});

	it('marks FAIL when the watchdog has not fired yet and the verify prints its FAIL line', async() =>
	{
		mockSequentialOutputs([
			passLines(2, 'launch'),
			'USER_DEBUG [25]|DEBUG|79d FAIL: the one-off watchdog has not fired yet'
		]);

		const results = await runSection79c();

		expect(results['section-79c'].result).toBe('FAIL');
		expect(results['section-79c'].score).toBe('2/3');
	});
});

describe('log-fingerprint flood-control section (66)', () =>
{
	// Launch + verify section with NO CMDT fixture: publish fingerprinted entries via the global
	// withFingerprint API, wait for LogEntryEvent__e delivery, then verify the persisted
	// detail/rollup shape. The 30s wait is stubbed to fire immediately so the unit test stays fast.
	// The mock returns N PASS lines per script call (launch 2 + verify 9 = 11), so the aggregate
	// score can be asserted and the absence of any fixture deploy confirmed.
	fireEveryWaitImmediately();

	it('section 66 aggregates 11 passes from launch + verify and deploys no fixture', async() =>
	{
		mockPassCounts([
			2,
			9
		], 'q');

		const results = await runSection66();

		expect(results['section-66'].result).toBe('PASS');
		expect(results['section-66'].score).toBe('11/11');
		expect(deployCmdtState).not.toHaveBeenCalled();
	});

	it('section 66 marks FAIL when the verify under-passes', async() =>
	{
		mockPassCounts([
			2,
			8
		], 'q');

		const results = await runSection66();

		expect(results['section-66'].result).toBe('FAIL');
		expect(results['section-66'].score).toBe('10/11');
	});

	it('section 66 marks FAIL when a script reports a failure even at full pass count', async() =>
	{
		const verifyLines = Array.from({length: 9}, (_, i) => `USER_DEBUG [5]|DEBUG|66b-${i} PASS: scenario`);
		verifyLines.push('USER_DEBUG [9]|DEBUG|66b-x FAIL: broken');
		const outputs = [
			[
				'USER_DEBUG [5]|DEBUG|66-launch-emit PASS: scenario',
				'USER_DEBUG [5]|DEBUG|66-launch-handoff PASS: scenario'
			].join('\n'),
			verifyLines.join('\n')
		];
		exec.mockImplementation((cmd, opts, callback) =>
		{
			callback(null, outputs.shift() || '');
		});

		const results = await runSection66();

		expect(results['section-66'].result).toBe('FAIL');
	});
});

describe('framework-wide bypass audit section (65)', () =>
{
	// Launch + verify split: the launch half exercises the four bypass surfaces and a
	// bypass at log level ERROR, two test-builder saves, a refused access-level change and a save through a
	// commitWork override that sets user mode, and persists a Foobar__c handoff (6 PASS incl. the 65f flag check);
	// the verify half polls for the object-qualified audit targets, the flood-control shape, the ERROR-level entry,
	// the 65i entries of the three lower-level saves, the two builder entries, the refused change and the user-mode
	// save (12 PASS).
	// The 30s persistence wait
	// is stubbed to fire immediately.
	fireEveryWaitImmediately();

	it('section 65 aggregates 18 passes from launch + verify and deploys no fixture', async() =>
	{
		mockPassCounts([
			6,
			12
		], 'q');

		const results = await runSection65();

		expect(results['section-65'].result).toBe('PASS');
		expect(results['section-65'].score).toBe('18/18');
		expect(results['section-65'].notes).toContain('Launch: 6/6, Verify: 12/12');
		expect(deployCmdtState).not.toHaveBeenCalled();
	});

	it('section 65 marks FAIL when the verify under-passes', async() =>
	{
		mockPassCounts([
			6,
			11
		], 'q');

		const results = await runSection65();

		expect(results['section-65'].result).toBe('FAIL');
		expect(results['section-65'].score).toBe('17/18');
	});

	it('section 65 marks FAIL when a script reports a failure even at full pass count', async() =>
	{
		const verifyLines = Array.from({length: 12}, (_, i) => `USER_DEBUG [5]|DEBUG|65b-${i} PASS: scenario`);
		verifyLines.push('USER_DEBUG [9]|DEBUG|65b-x FAIL: broken');
		const outputs = [
			[
				'USER_DEBUG [5]|DEBUG|65j-launch PASS: scenario',
				'USER_DEBUG [5]|DEBUG|65k-launch PASS: scenario',
				'USER_DEBUG [5]|DEBUG|65m-launch PASS: scenario',
				'USER_DEBUG [5]|DEBUG|65h-launch PASS: scenario',
				'USER_DEBUG [5]|DEBUG|65-launch PASS: scenario',
				'USER_DEBUG [5]|DEBUG|65f PASS: scenario'
			].join('\n'),
			verifyLines.join('\n')
		];
		exec.mockImplementation((cmd, opts, callback) =>
		{
			callback(null, outputs.shift() || '');
		});

		const results = await runSection65();

		expect(results['section-65'].result).toBe('FAIL');
	});
});

describe('masking CMDT collision section (77)', () =>
{
	// Seeded + recovery section: the runner deploys the collision-clone fixture (an org-local
	// MaskingRule sharing the packaged MaskPaymentCard DeveloperName), proves framework inserts
	// survive on the engine fallback, deletes the clone, and proves fast-path recovery plus the
	// persisted collision WARN. The 15s log-persistence wait is stubbed to fire immediately.
	fireEveryWaitImmediately();

	it('section 77 deploys the collision clone, deletes it, and aggregates 5 passes', async() =>
	{
		mockPassCounts([
			2,
			3
		], 'q');

		const results = await runSection77();

		expect(results['section-77'].result).toBe('PASS');
		expect(results['section-77'].score).toBe('5/5');
		expect(deployCmdtState).toHaveBeenCalledWith('collision-clone');
		expect(deleteCmdtRecords).toHaveBeenCalledWith(['kern__MaskingRule.MaskPaymentCard']);
	});

	it('section 77 runs deploy → seeded script → delete → recovery script, with the 30s persistence wait', async() =>
	{
		mockPassCounts([
			2,
			3
		], 'q');

		await runSection77();

		const deployOrder = deployCmdtState.mock.invocationCallOrder[0];
		const deleteOrder = deleteCmdtRecords.mock.invocationCallOrder[0];
		const scriptOrders = exec.mock.invocationCallOrder;
		expect(deployOrder).toBeLessThan(scriptOrders[0]);
		expect(scriptOrders[0]).toBeLessThan(deleteOrder);
		expect(deleteOrder).toBeLessThan(scriptOrders[1]);
		expect(global.setTimeout).toHaveBeenCalledWith(expect.any(Function), BACKGROUND_WORK_WAIT_MILLISECONDS);
	});

	it('section 77 deletes the clone and surfaces the failure when the delete itself throws', async() =>
	{
		mockPassCounts([
			2,
			3
		], 'q');
		deleteCmdtRecords.mockImplementationOnce(() =>
		{
			throw new Error('CMDT delete failed for kern__MaskingRule.MaskPaymentCard');
		});

		await expect(runSection77()).rejects.toThrow('CMDT delete failed');
		expect(deleteCmdtRecords).toHaveBeenCalled();
	});

	it('section 77 marks FAIL when the seeded half under-passes (the pre-fallback brick)', async() =>
	{
		mockPassCounts([
			0,
			3
		], 'q');

		const results = await runSection77();

		expect(results['section-77'].result).toBe('FAIL');
		expect(results['section-77'].score).toBe('3/5');
	});

	it('section 77 marks FAIL when a script reports a failure even at full pass count', async() =>
	{
		const outputs = [
			[
				'USER_DEBUG [5]|DEBUG|77a PASS: scenario',
				'USER_DEBUG [5]|DEBUG|77b PASS: scenario'
			].join('\n'),
			[
				'USER_DEBUG [5]|DEBUG|77a PASS: scenario',
				'USER_DEBUG [5]|DEBUG|77b PASS: scenario',
				'USER_DEBUG [5]|DEBUG|77c PASS: scenario',
				'USER_DEBUG [9]|DEBUG|77x FAIL: broken'
			].join('\n')
		];
		exec.mockImplementation((cmd, opts, callback) =>
		{
			callback(null, outputs.shift() || '');
		});

		const results = await runSection77();

		expect(results['section-77'].result).toBe('FAIL');
	});
});

describe('runBatch', () =>
{
	it('should process all scripts and return results', async() =>
	{
		exec.mockImplementation((cmd, opts, callback) =>
		{
			callback(null, 'USER_DEBUG [5]|DEBUG|1a PASS: test');
		});

		const results = await runBatch(TWO_PASSING_SCRIPTS, 2);

		expect(results['section-1'].result).toBe('PASS');
		expect(results['section-1'].score).toBe('1/1');
		expect(results['section-2'].result).toBe('PASS');
	});

	it('should mark FAIL when pass count does not match expected', async() =>
	{
		exec.mockImplementation((cmd, opts, callback) =>
		{
			callback(null, 'USER_DEBUG [5]|DEBUG|1a PASS: test');
		});

		const scripts = [{section: 1, file: 'test.apex', expected: 5}];
		const results = await runBatch(scripts, 1);

		expect(results['section-1'].result).toBe('FAIL');
		expect(results['section-1'].score).toBe('1/5');
	});

	it('should mark FAIL when there are failures even with correct pass count', async() =>
	{
		exec.mockImplementation((cmd, opts, callback) =>
		{
			callback(null, [
				'USER_DEBUG [5]|DEBUG|1a PASS: test',
				'USER_DEBUG [10]|DEBUG|1b FAIL: broken'
			].join('\n'));
		});

		const scripts = [{section: 1, file: 'test.apex', expected: 1}];
		const results = await runBatch(scripts, 1);

		expect(results['section-1'].result).toBe('FAIL');
	});

	it('should respect concurrency limit', async() =>
	{
		let concurrentCount = 0;
		let maxConcurrent = 0;

		exec.mockImplementation((cmd, opts, callback) =>
		{
			concurrentCount++;
			maxConcurrent = Math.max(maxConcurrent, concurrentCount);
			setTimeout(() =>
			{
				concurrentCount--;
				callback(null, 'USER_DEBUG [5]|DEBUG|1a PASS: test');
			}, 10);
		});

		const scripts = Array.from({length: 10}, (_, i) => ({
			section: i + 1, file: `test-${i + 1}.apex`, expected: 1
		}));

		await runBatch(scripts, 3);

		expect(maxConcurrent).toBeLessThanOrEqual(3);
	});
});

describe('runBatch serial retry of concurrent-batch failures', () =>
{
	// Concurrency flakes (sections 54 and 65 both hit them) fail inside the parallel
	// worker pool but pass in isolation. After the pool drains, runBatch retries each
	// failed section ONCE, serially, and captures the raw sf output of every failed
	// attempt under release-testing/test-results/phase2-failures/<org alias>/ for diagnosis —
	// the pre-retry runner discarded the raw output, leaving 0/N scores unexplainable.
	let writeSpy;
	let mkdirSpy;

	beforeEach(() =>
	{
		jest.clearAllMocks();
		writeSpy = jest.spyOn(fs, 'writeFileSync').mockImplementation(() => undefined);
		mkdirSpy = jest.spyOn(fs, 'mkdirSync').mockImplementation(() => undefined);
	});

	afterEach(() =>
	{
		writeSpy.mockRestore();
		mkdirSpy.mockRestore();
	});

	it('retries a failed section serially and records the recovered PASS with a retried flag', async() =>
	{
		mockPerScriptAttempts({
			'test-1.apex': [
				'',
				'USER_DEBUG [5]|DEBUG|1a PASS: recovered'
			], 'test-2.apex': ['USER_DEBUG [5]|DEBUG|2a PASS: test']
		});

		const results = await runBatch(TWO_PASSING_SCRIPTS, 2);

		expect(results['section-1'].result).toBe('PASS');
		expect(results['section-1'].score).toBe('1/1');
		expect(results['section-1'].retried).toBe(true);
		expect(results['section-2'].retried).toBeUndefined();
		expect(exec).toHaveBeenCalledTimes(3);
	});

	it('keeps FAIL when the serial retry also fails', async() =>
	{
		mockPerScriptAttempts({
			'test-1.apex': [
				'',
				''
			]
		});

		const scripts = [{section: 1, file: 'test-1.apex', expected: 4}];
		const results = await runBatch(scripts, 1);

		expect(results['section-1'].result).toBe('FAIL');
		expect(results['section-1'].score).toBe('0/4');
		expect(results['section-1'].retried).toBe(true);
		expect(exec).toHaveBeenCalledTimes(2);
	});

	it('does not retry sections that passed on the first attempt', async() =>
	{
		mockPerScriptAttempts({
			'test-1.apex': ['USER_DEBUG [5]|DEBUG|1a PASS: test'], 'test-2.apex': ['USER_DEBUG [5]|DEBUG|2a PASS: test']
		});

		await runBatch(TWO_PASSING_SCRIPTS, 2);

		expect(exec).toHaveBeenCalledTimes(2);
	});

	it('captures the raw output of every failed attempt under phase2-failures', async() =>
	{
		mockPerScriptAttempts({
			'test-1.apex': [
				'USER_DEBUG [5]|DEBUG|1a FAIL: broken on attempt one',
				'USER_DEBUG [5]|DEBUG|1a FAIL: broken on attempt two'
			]
		});

		const scripts = [{section: 1, file: 'test-1.apex', expected: 1}];
		await runBatch(scripts, 1);

		const writtenPaths = writeSpy.mock.calls.map(call => call[0]);
		const failureFolder = path.join('test-results', 'phase2-failures', authFolderName(getSubscriberOrgAlias()));
		expect(writtenPaths.some(p => p.includes(failureFolder) && p.endsWith('section-1.log'))).toBe(true);
		expect(writtenPaths.some(p => p.includes(failureFolder) && p.endsWith('section-1-retry.log'))).toBe(true);
		const firstAttemptWrite = writeSpy.mock.calls.find(call => String(call[0]).endsWith('section-1.log'));
		expect(firstAttemptWrite[1]).toContain('broken on attempt one');
	});
});

describe('runOrchestratedSection serial retry + raw-capture', () =>
{
	// Orchestrated sections (CMDT fixture cycles, launch + verify splits) used to bypass
	// the runBatch retry entirely: a FAIL needed a manual isolated rerun and left no raw
	// output behind (the 1.3.0-3 battery false-FAILed section 66 on a cold org with zero
	// diagnostics). runOrchestratedSection wraps a whole section function with the same
	// contract runBatch gives independent scripts: capture every sub-script's raw output
	// on failure, re-run the full section ONCE serially (fixture deploys included — the
	// proven manual remedy, automated), and print an uppercase PASS/FAIL summary line the
	// battery monitor can grep (the sections' own lines are lowercase "n pass, n fail").
	let writeSpy;
	let mkdirSpy;
	let logSpy;

	beforeEach(() =>
	{
		jest.clearAllMocks();
		writeSpy = jest.spyOn(fs, 'writeFileSync').mockImplementation(() => undefined);
		mkdirSpy = jest.spyOn(fs, 'mkdirSync').mockImplementation(() => undefined);
		logSpy = jest.spyOn(console, 'log').mockImplementation(() => undefined);
	});

	afterEach(() =>
	{
		writeSpy.mockRestore();
		mkdirSpy.mockRestore();
		logSpy.mockRestore();
	});

	it('returns a first-attempt PASS untouched and writes no failure log', async() =>
	{
		mockSequentialOutputs([passLines(6, 'first attempt')]);

		const results = await runOrchestratedSection(67, runSection67);

		expect(results['section-67'].result).toBe('PASS');
		expect(results['section-67'].score).toBe('6/6');
		expect(results['section-67'].retried).toBeUndefined();
		expect(exec).toHaveBeenCalledTimes(1);
		expect(writeSpy.mock.calls.map(call => String(call[0])).some(p => p.includes('phase2-failures'))).toBe(false);
	});

	it('re-runs the full section (fixture deploys included) after a FAIL and records the recovered PASS with a retried flag', async() =>
	{
		mockSequentialOutputs([
			passLines(5, 'under-passing attempt'),
			passLines(6, 'recovered attempt')
		]);

		const results = await runOrchestratedSection(67, runSection67);

		expect(results['section-67'].result).toBe('PASS');
		expect(results['section-67'].score).toBe('6/6');
		expect(results['section-67'].retried).toBe(true);
		expect(exec).toHaveBeenCalledTimes(2);
		expect(deployCmdtState).toHaveBeenCalledTimes(4);
	});

	it('keeps FAIL when the retry also fails and captures the raw output of both attempts with sub-script identification', async() =>
	{
		mockSequentialOutputs([
			passLines(5, 'attempt-one'),
			passLines(4, 'attempt-two')
		]);

		const results = await runOrchestratedSection(67, runSection67);

		expect(results['section-67'].result).toBe('FAIL');
		expect(results['section-67'].score).toBe('4/6');
		expect(results['section-67'].retried).toBe(true);

		const firstWrite = writeSpy.mock.calls.find(call => String(call[0]).endsWith('section-67.log'));
		const retryWrite = writeSpy.mock.calls.find(call => String(call[0]).endsWith('section-67-retry.log'));
		expect(String(firstWrite[0])).toContain('phase2-failures');
		expect(firstWrite[1]).toContain('attempt-one');
		expect(firstWrite[1]).toContain('section-67-post-trigger-actions.apex');
		expect(retryWrite[1]).toContain('attempt-two');
	});

	it('prints an uppercase FAIL summary line with the final score for the battery monitor to grep', async() =>
	{
		mockSequentialOutputs([
			passLines(5, 'attempt-one'),
			passLines(4, 'attempt-two')
		]);

		await runOrchestratedSection(67, runSection67);

		const printed = logSpy.mock.calls.map(call => call.join(' '));
		expect(printed.some(line => /Section 67.*FAIL.*\(4\/6\)/.test(line))).toBe(true);
	});

	it('does not retry a section that throws: captures the partial raw output to an aborted log and rethrows', async() =>
	{
		mockSequentialOutputs([passLines(2, 'seeded half')]);
		deleteCmdtRecords.mockImplementationOnce(() =>
		{
			throw new Error('CMDT delete failed for kern__MaskingRule.MaskPaymentCard');
		});

		await expect(runOrchestratedSection(77, runSection77)).rejects.toThrow('CMDT delete failed');

		expect(exec).toHaveBeenCalledTimes(1);
		expect(deployCmdtState).toHaveBeenCalledTimes(1);
		const abortedWrite = writeSpy.mock.calls.find(call => String(call[0]).endsWith('section-77-aborted.log'));
		expect(String(abortedWrite[0])).toContain('phase2-failures');
		expect(abortedWrite[1]).toContain('seeded half');
	});
});

describe('ORCHESTRATED_SECTIONS', () =>
{
	it('lists every orchestrated section in the exact main() execution order', () =>
	{
		expect(ORCHESTRATED_SECTIONS.map(entry => entry.section)).toEqual([
			3,
			11,
			22,
			27,
			31,
			55,
			63,
			60,
			34,
			35,
			42,
			43,
			56,
			76,
			67,
			68,
			69,
			70,
			90,
			71,
			72,
			75,
			'75c',
			66,
			65,
			77,
			78,
			79,
			'79c'
		]);
	});

	it('carries a runnable section function and a step header for each entry', () =>
	{
		for(const entry of ORCHESTRATED_SECTIONS)
		{
			expect(typeof entry.run).toBe('function');
			expect(typeof entry.header).toBe('string');
			expect(entry.header.length).toBeGreaterThan(0);
		}
	});
});

describe('runScanner', () =>
{
	const FIXTURE_SCAN_PROBLEMS = [
		'kerndx/use-component-builder',
		'kerndx/use-component-builder',
		'kerndx/use-component-builder',
		'kerndx/no-console-log',
		'kerndx/no-console-log',
		'kerndx/no-console-log'
	];

	const ALLOWED_COMPONENTS = require('../runner/lightning-element-components.json').components;

	// An ESLint JSON report with one file that holds one problem for each rule named, in the component named.
	function eslintReport(ruleIds, component = 'component')
	{
		return JSON.stringify([{filePath: `/lwc/${component}/${component}.js`, messages: ruleIds.map(ruleId => ({ruleId, severity: 2}))}]);
	}

	// The framework scan as it reads when every allowed component extends LightningElement, plus the reports given.
	function frameworkReport(...extraReports)
	{
		const allowed = ALLOWED_COMPONENTS.map(component => JSON.parse(eslintReport(['kerndx/use-component-builder'], component))[0]);
		return JSON.stringify([...allowed, ...extraReports.flatMap(report => JSON.parse(report))]);
	}

	// ESLint ends with exit code 1 when it finds a problem: the report is on the error the command throws.
	function eslintFoundProblems(ruleIds)
	{
		return Object.assign(new Error('Command failed: npx eslint'), {status: 1, stdout: eslintReport(ruleIds)});
	}

	// Answers the fixture scan and the framework scan with the outcomes given; the code analyzer prints nothing.
	function mockScans(fixtureScan, frameworkScan)
	{
		execSync.mockImplementation((command) =>
		{
			if(!command.startsWith('npx eslint'))
			{
				return '';
			}
			const outcome = command.includes('--rule') ? frameworkScan : fixtureScan;
			if(outcome instanceof Error)
			{
				throw outcome;
			}
			return outcome;
		});
	}

	beforeEach(() =>
	{
		jest.clearAllMocks();
		jest.spyOn(console, 'log').mockImplementation(() => undefined);
		jest.spyOn(fs, 'rmSync').mockImplementation(() => undefined);
		jest.spyOn(fs, 'existsSync').mockReturnValue(false);
	});

	afterEach(() =>
	{
		console.log.mockRestore();
		fs.rmSync.mockRestore();
		fs.existsSync.mockRestore();
	});

	it('records every problem the fixture scan reports, though ESLint ends with exit code 1 when it finds one', async() =>
	{
		mockScans(eslintFoundProblems(FIXTURE_SCAN_PROBLEMS), frameworkReport());

		const {eslint} = await runScanner();

		expect(eslint.fixtureViolations).toBe(FIXTURE_SCAN_PROBLEMS.length);
		expect(eslint.frameworkViolations).toBe(0);
		expect(eslint.notes).toBe('');
	});

	it('runs the fixture scan in the scanner fixture folder and the framework scan in the framework components folder', async() =>
	{
		mockScans(eslintReport([]), eslintReport([]));

		await runScanner();

		const eslintCalls = execSync.mock.calls.filter(([command]) => command.startsWith('npx eslint'));
		expect(eslintCalls).toHaveLength(2);
		expect(eslintCalls[0][1].cwd).toMatch(/release-testing[\\/]scanner[\\/]lwc$/);
		expect(eslintCalls[1][1].cwd).toMatch(/force-app[\\/]main[\\/]default[\\/]lwc$/);
	});

	it('counts only component-builder problems in the framework scan, as the runbook does', async() =>
	{
		mockScans(eslintReport([]), eslintFoundProblems(['kerndx/use-component-builder', 'no-await-in-loop']));

		const {eslint} = await runScanner();

		expect(eslint.frameworkViolations).toBe(1);
	});

	it('allows the listed components to extend LightningElement and counts any other component', async() =>
	{
		mockScans(eslintReport([]), frameworkReport(eslintReport(['kerndx/use-component-builder'], 'newComponent')));

		const {eslint} = await runScanner();

		expect(eslint.frameworkViolations).toBe(1);
		expect(eslint.notes).toBe('');
	});

	it('reads zero when only the listed components extend LightningElement', async() =>
	{
		mockScans(eslintReport([]), frameworkReport());

		const {eslint} = await runScanner();

		expect(eslint.frameworkViolations).toBe(0);
		expect(eslint.notes).toBe('');
	});

	it('names a listed component the rule no longer reports, so the list can shrink', async() =>
	{
		const [movedComponent] = ALLOWED_COMPONENTS;
		const stillReported = JSON.parse(frameworkReport()).filter(file => !file.filePath.includes(`/${movedComponent}/`));
		mockScans(eslintReport([]), JSON.stringify(stillReported));

		const {eslint} = await runScanner();

		expect(eslint.frameworkViolations).toBe(0);
		expect(eslint.notes).toContain(movedComponent);
	});

	it('counts a fixture file ESLint could not read as a parse failure, not as a fixture problem', async() =>
	{
		const unreadableFile = {filePath: '/lwc/broken/broken.js', messages: [{ruleId: null, fatal: true, severity: 2, message: 'Parsing error: Unexpected token'}]};
		const fixtureReport = JSON.stringify([...JSON.parse(eslintReport(FIXTURE_SCAN_PROBLEMS)), unreadableFile]);
		mockScans(Object.assign(new Error('Command failed: npx eslint'), {status: 1, stdout: fixtureReport}), frameworkReport());

		const {eslint} = await runScanner();

		expect(eslint.fixtureViolations).toBe(FIXTURE_SCAN_PROBLEMS.length);
		expect(eslint.fixtureParseFailures).toBe(1);
	});

	it('counts a framework file ESLint could not read as a parse failure, not as a framework violation', async() =>
	{
		const unreadableFile = {filePath: '/lwc/broken/broken.js', messages: [{ruleId: null, fatal: true, severity: 2, message: 'Parsing error: Unexpected token'}]};
		mockScans(eslintReport([]), frameworkReport(JSON.stringify([unreadableFile])));

		const {eslint} = await runScanner();

		expect(eslint.frameworkViolations).toBe(0);
		expect(eslint.frameworkParseFailures).toBe(1);
	});

	it('reads zero framework parse failures when every framework file can be read', async() =>
	{
		mockScans(eslintReport([]), frameworkReport());

		const {eslint} = await runScanner();

		expect(eslint.frameworkParseFailures).toBe(0);
	});

	it('records no count, and says why, when a scan cannot report', async() =>
	{
		mockScans(Object.assign(new Error('Command failed: npx eslint (bad configuration)'), {status: 2, stdout: ''}), eslintReport([]));

		const {eslint} = await runScanner();

		expect(eslint.fixtureViolations).toBeNull();
		expect(eslint.notes).toContain('Fixture scan failed');
		expect(eslint.frameworkViolations).toBe(0);
	});
});
