// SPDX-License-Identifier: Apache-2.0
/**
 * @description Jest unit tests for the scheduledJobEditor LWC component: what the record-page editor adds to the
 *              shared scheduled job form. The form itself is tested through this editor in scheduledJobEditorForm's suite.
 *
 * @author Jason van Beukering
 * @date March 2026, November 2026
 */
import LOAD_RECORD_FAILED from '@salesforce/label/c.ScheduledJob_LoadRecordFailed';
import CREATED from '@salesforce/label/c.ScheduledJob_Created';
import SAVED from '@salesforce/label/c.ScheduledJob_Saved';
import SAVE_FAILED from '@salesforce/label/c.ScheduledJob_SaveFailed';
import * as utilitySystem from 'c/utilitySystem';
// noinspection JSUnresolvedReference - mock helpers are provided by the c/componentBuilder jest mock at run time
import {mockRedirectToRecordPage, mockShowErrorToast, mockShowSuccessToast} from 'c/componentBuilder';
import * as uiRecordApi from 'lightning/uiRecordApi';
import {
	CLASS_FIELD_TEXTS, classNameRefusal, createFormContext, findPropertyDescriptor, flushPromises, readBundleTemplate, registerScheduledJobFormMocks, renderedClassFieldNotes,
	saveFrom, typeIntoClassFieldAndWaitForThePause
} from '../../scheduledJobEditorForm/__tests__/fixtures/editorFormTestSupport';

// No c/* module is jest.mock'd here: such a mock is keyed by the raw specifier, and once another suite in the same worker
// has loaded the real module the component's import resolves to another id, so the mock silently stops intercepting.
// c/componentBuilder comes from its moduleNameMapper mock in jest.config.js, whose toast and redirectToRecordPage mocks
// the tests watch. The other modules use patterns that keep working whatever ran first: lightning/uiRecordApi is the
// sfdx-lwc-jest stub (getFieldValue and notifyRecordUpdateAvailable are jest.fn), c/utilitySystem's reduceErrors is spied
// on below, and c/cronExpressionEditor renders for real.

jest.mock('@salesforce/schema/ScheduledJob__c.ExecutionMode__c', () => ({default: 'ScheduledJob__c.ExecutionMode__c'}), {virtual: true});
jest.mock('@salesforce/schema/ScheduledJob__c.RunPriority__c', () => ({default: 'ScheduledJob__c.RunPriority__c'}), {virtual: true});
jest.mock('@salesforce/schema/ScheduledJob__c.OverlapPolicy__c', () => ({default: 'ScheduledJob__c.OverlapPolicy__c'}), {virtual: true});

jest.mock('@salesforce/apex/CTRL_ScheduledJob.getJobRunnerState', () => ({default: jest.fn()}), {virtual: true});
jest.mock('@salesforce/apex/CTRL_ScheduledJob.previewNextRun', () => ({default: jest.fn()}), {virtual: true});

// The job runner labels resolve to their shipped values so the notes, the option labels and the
// next-run line can be asserted as a subscriber reads them, rather than as the default 'c.X' stub.
jest.mock('@salesforce/label/c.ScheduledJob_ExecutionMode', () => ({default: 'Execution mode'}), {virtual: true});
jest.mock('@salesforce/label/c.ScheduledJob_ExecutionModeOwn', () => ({default: 'Its own scheduled job'}), {virtual: true});
jest.mock('@salesforce/label/c.ScheduledJob_ExecutionModeJobRunner', () => ({default: 'Job runner'}), {virtual: true});
jest.mock('@salesforce/label/c.ScheduledJob_JobRunnerInactiveNote', () => ({default: 'Activate the job runner in Health Check first; this job will wait until then.'}),
		{virtual: true});
jest.mock('@salesforce/label/c.ScheduledJob_JobRunnerActiveNote',
		() => ({default: 'This job runs at the first job runner check on or after each scheduled time (the runner checks every {0} minutes).'}), {virtual: true});
jest.mock('@salesforce/label/c.ScheduledJob_JobRunnerPermissionNote', () => ({default: 'You need the Manage Job Runner permission to put a job on the job runner.'}),
		{virtual: true});
jest.mock('@salesforce/label/c.ScheduledJob_JobRunnerCheckFailedNote', () => ({default: 'The job runner could not be checked. Reload the page to try again.'}), {virtual: true});
jest.mock('@salesforce/label/c.ScheduledJob_RunPriority', () => ({default: 'Run priority'}), {virtual: true});
jest.mock('@salesforce/label/c.ScheduledJob_RunPriorityHelp', () => ({default: 'Lower numbers start first when several jobs are due at the same check. Leave blank to go last.'}),
		{virtual: true});
jest.mock('@salesforce/label/c.ScheduledJob_OverlapPolicy', () => ({default: 'Overlap policy'}), {virtual: true});
jest.mock('@salesforce/label/c.ScheduledJob_OverlapPolicySkip', () => ({default: 'Skip this run while the previous one is still running'}), {virtual: true});
jest.mock('@salesforce/label/c.ScheduledJob_OverlapPolicyAllow', () => ({default: 'Allow runs to overlap'}), {virtual: true});
jest.mock('@salesforce/label/c.ScheduledJob_NextRunPreview', () => ({default: 'Next run: {0}'}), {virtual: true});
jest.mock('@salesforce/label/c.ScheduledJob_NextRunPreviewUnavailable', () => ({default: 'Next run: not available until the expression is valid'}), {virtual: true});

registerScheduledJobFormMocks();

const RUNNER_CHECK_INTERVAL_MINUTES = 15;
const SLOWER_RUNNER_CHECK_INTERVAL_MINUTES = 30;
const PERMISSION_NOTE_TEXT = 'You need the Manage Job Runner permission to put a job on the job runner.';
const CHECK_FAILED_NOTE_TEXT = 'The job runner could not be checked. Reload the page to try again.';
const INACTIVE_NOTE_TEXT = 'Activate the job runner in Health Check first; this job will wait until then.';
const JOB_RUNNER_MODE = 'JobRunner';
const EARLIER_NEXT_RUN = '2026-09-11T14:15:00.000Z';
const LATER_NEXT_RUN = '2026-09-11T15:00:00.000Z';
const LISTED_CLASS_NAME = 'SCHED_PurgeRecords';
const REFUSED_CLASS_NAME = 'SCHED_NoSuchClass';
const SEARCH_TERM = 'Ac';

describe('c-scheduled-job-editor', () =>
{
	const editorComponent = require('c/scheduledJobEditor').default;
	const prototype = editorComponent.prototype;
	const {getFieldValue, notifyRecordUpdateAvailable} = uiRecordApi;
	const getParameterDefinitions = require('@salesforce/apex/CTRL_ScheduledJob.getParameterDefinitions').default;
	const getSchedulableClasses = require('@salesforce/apex/CTRL_ScheduledJob.getSchedulableClasses').default;
	const getUserTimezone = require('@salesforce/apex/CTRL_ScheduledJob.getUserTimezone').default;
	const saveRecord = require('@salesforce/apex/CTRL_ScheduledJob.saveRecord').default;
	const getJobRunnerState = require('@salesforce/apex/CTRL_ScheduledJob.getJobRunnerState').default;
	const previewNextRun = require('@salesforce/apex/CTRL_ScheduledJob.previewNextRun').default;

	const getGetter = (name) => findPropertyDescriptor(prototype, name).get;

	const createMockContext = (overrides = {}) => createFormContext(prototype, {
		showSuccessToast: mockShowSuccessToast,
		showErrorToast: mockShowErrorToast,
		redirectToRecordPage: mockRedirectToRecordPage,
		loadJobRunnerState: jest.fn().mockResolvedValue(),
		refreshNextRunPreview: jest.fn(), ...overrides
	});

	const mountEditor = () =>
	{
		const {createElement} = require('lwc');
		let element = createElement('c-scheduled-job-editor', {is: editorComponent});
		document.body.appendChild(element);
		return element;
	};

	// The editor asks for the job runner state one browser task after it asks for the class list, so the two reads
	// never share a request. A timer set here runs after the editor's own, so the runner read has been sent by then.
	const waitForTheReadsToAnswer = async() =>
	{
		await new Promise((resolve) =>
		{
			setTimeout(resolve, 0);
		});
		await flushPromises();
	};

	// A read that never answers, so a test can look at the editor while it waits.
	const neverAnswers = () => new Promise(() =>
	{
	});

	// Hands the editor a saved job that runs on the job runner, through the record wire.
	const emitJobOnTheRunner = async() =>
	{
		getFieldValue.mockImplementation((record, field) => (field === 'ScheduledJob__c.ExecutionMode__c' ? JOB_RUNNER_MODE : null));
		uiRecordApi.getRecord.emit({fields: {}});
		await flushPromises();
	};

	const findByTestId = (element, testId) => element.shadowRoot.querySelector(`[data-testid="${testId}"]`);

	// A spy on the real module's export, not a jest.mock of c/utilitySystem: such a mock stops intercepting once another
	// suite in the same worker has loaded the real module, while a spy replaces the export the component itself calls.
	beforeEach(() =>
	{
		jest.spyOn(utilitySystem, 'reduceErrors').mockReturnValue('mock error detail');
		// The stub's getFieldValue reads a real record; these tests program each answer, so every test starts with none.
		getFieldValue.mockReset();
	});

	afterEach(() =>
	{
		utilitySystem.reduceErrors.mockRestore();
		jest.clearAllMocks();
	});

	describe('class structure', () =>
	{
		it.each([
			'isJobRunnerMode',
			'executionModeOptions',
			'isExecutionModeDisabled',
			'showPermissionNote',
			'hasJobRunnerAnswer',
			'showJobRunnerCheckFailedNote',
			'activeCheckIntervalMinutes',
			'jobRunnerNote',
			'overlapPolicyOptions',
			'nextRunPreviewLabel'
		])('has %s getter', (getterName) =>
		{
			let descriptor = Object.getOwnPropertyDescriptor(prototype, getterName);
			expect(descriptor).toBeDefined();
			expect(typeof descriptor.get).toBe('function');
		});

		it.each([
			'handleExecutionModeChange',
			'handleRunPriorityChange',
			'handleOverlapPolicyChange',
			'loadJobRunnerState',
			'refreshNextRunPreview'
		])('has %s method', (methodName) =>
		{
			expect(typeof prototype[methodName]).toBe('function');
		});
	});

	describe('DOM rendering', () =>
	{
		describe('execution mode', () =>
		{
			it('offers both modes and disables the runner option without the permission', async() =>
			{
				getJobRunnerState.mockResolvedValue({isActive: true, checkIntervalMinutes: RUNNER_CHECK_INTERVAL_MINUTES, canManage: false});
				let element = mountEditor();
				await waitForTheReadsToAnswer();

				let radio = element.shadowRoot.querySelector('[data-testid="execution-mode"]');
				expect(radio).not.toBeNull();
				expect(radio.options.map((option) => option.value)).toEqual([
					'OwnScheduledJob',
					'JobRunner'
				]);
				expect(radio.disabled).toBe(true);
				expect(element.shadowRoot.querySelector('[data-testid="job-runner-permission-note"]').textContent).toBe(PERMISSION_NOTE_TEXT);
				expect(findByTestId(element, 'job-runner-check-failed-note')).toBeNull();
			});

			it('says nothing about the job runner before the server answers', async() =>
			{
				getJobRunnerState.mockReturnValue(neverAnswers());
				let element = mountEditor();
				await waitForTheReadsToAnswer();

				expect(getJobRunnerState).toHaveBeenCalled();
				expect(findByTestId(element, 'execution-mode').disabled).toBe(true);
				expect(findByTestId(element, 'job-runner-permission-note')).toBeNull();
				expect(findByTestId(element, 'job-runner-check-failed-note')).toBeNull();
				expect(findByTestId(element, 'job-runner-note')).toBeNull();
			});

			it('keeps a job already on the runner editable before the server answers', async() =>
			{
				getJobRunnerState.mockReturnValue(neverAnswers());
				let element = mountEditor();
				await waitForTheReadsToAnswer();
				await emitJobOnTheRunner();

				expect(findByTestId(element, 'execution-mode').value).toBe(JOB_RUNNER_MODE);
				expect(findByTestId(element, 'execution-mode').disabled).toBe(false);
				expect(findByTestId(element, 'run-priority')).not.toBeNull();
				expect(findByTestId(element, 'job-runner-permission-note')).toBeNull();
				expect(findByTestId(element, 'job-runner-check-failed-note')).toBeNull();
				expect(findByTestId(element, 'job-runner-note')).toBeNull();
			});

			// A new job after a failed read, or after an empty answer: the check-failed note, the runner option closed
			// and no permission note.
			it.each([
				[
					'shows the check-failed note when the job runner cannot be read',
					() => getJobRunnerState.mockRejectedValue(new Error('no access'))
				],
				[
					'treats an empty answer as a failed read',
					() => getJobRunnerState.mockResolvedValue(null)
				]
			])('%s', async(testName, setUpTheRunnerAnswer) =>
			{
				setUpTheRunnerAnswer();
				let element = mountEditor();
				await waitForTheReadsToAnswer();

				expect(findByTestId(element, 'job-runner-check-failed-note').textContent).toBe(CHECK_FAILED_NOTE_TEXT);
				expect(findByTestId(element, 'execution-mode').disabled).toBe(true);
				expect(findByTestId(element, 'job-runner-permission-note')).toBeNull();
			});

			it('keeps a job already on the runner editable when the job runner cannot be read', async() =>
			{
				getJobRunnerState.mockRejectedValue(new Error('no access'));
				let element = mountEditor();
				await waitForTheReadsToAnswer();
				await emitJobOnTheRunner();

				expect(findByTestId(element, 'execution-mode').disabled).toBe(false);
				expect(findByTestId(element, 'job-runner-check-failed-note').textContent).toBe(CHECK_FAILED_NOTE_TEXT);
				expect(findByTestId(element, 'job-runner-note')).toBeNull();
				expect(findByTestId(element, 'job-runner-permission-note')).toBeNull();
			});

			it('says a runner is inactive only once the server says so', async() =>
			{
				let answerRunnerRead;
				getJobRunnerState.mockReturnValue(new Promise((resolve) =>
				{
					answerRunnerRead = resolve;
				}));
				let element = mountEditor();
				await waitForTheReadsToAnswer();
				findByTestId(element, 'execution-mode').dispatchEvent(new CustomEvent('change', {detail: {value: JOB_RUNNER_MODE}}));
				await flushPromises();
				expect(findByTestId(element, 'job-runner-note')).toBeNull();

				answerRunnerRead({isActive: false, checkIntervalMinutes: null, canManage: true});
				await flushPromises();

				expect(findByTestId(element, 'job-runner-note').textContent).toBe(INACTIVE_NOTE_TEXT);
			});

			it('sends the job runner read apart from the class list read, and enables Execution mode on its answer', async() =>
			{
				jest.useFakeTimers();
				try
				{
					getSchedulableClasses.mockReturnValueOnce(neverAnswers());
					getJobRunnerState.mockResolvedValue({isActive: true, checkIntervalMinutes: RUNNER_CHECK_INTERVAL_MINUTES, canManage: true});
					// A read left over from an earlier test may still be waiting on a real timer, so the counts start here.
					// The first two checks run before anything is awaited, so no such read can add to the counts.
					getSchedulableClasses.mockClear();
					getJobRunnerState.mockClear();

					let element = mountEditor();
					expect(getSchedulableClasses).toHaveBeenCalledTimes(1);
					expect(getJobRunnerState).not.toHaveBeenCalled();

					jest.runOnlyPendingTimers();
					expect(getJobRunnerState).toHaveBeenCalledTimes(1);
					expect(getSchedulableClasses).toHaveBeenCalledTimes(1);

					await flushPromises();
					expect(findByTestId(element, 'execution-mode').disabled).toBe(false);
					expect(findByTestId(element, 'job-runner-permission-note')).toBeNull();
				}
				finally
				{
					jest.useRealTimers();
				}
			});

			it('sends no job runner read when the editor closes before the read starts', () =>
			{
				jest.useFakeTimers();
				try
				{
					getSchedulableClasses.mockReturnValueOnce(neverAnswers());
					getJobRunnerState.mockClear();

					let element = mountEditor();
					document.body.removeChild(element);
					jest.runOnlyPendingTimers();

					expect(getJobRunnerState).not.toHaveBeenCalled();
				}
				finally
				{
					jest.useRealTimers();
				}
			});

			it('shows the runner fields, the interval note and the next-run preview in runner mode', async() =>
			{
				getJobRunnerState.mockResolvedValue({isActive: true, checkIntervalMinutes: RUNNER_CHECK_INTERVAL_MINUTES, canManage: true});
				previewNextRun.mockResolvedValue('2026-09-11T14:15:00.000Z');
				let element = mountEditor();
				await waitForTheReadsToAnswer();

				element.shadowRoot.querySelector('[data-testid="execution-mode"]').dispatchEvent(new CustomEvent('change', {detail: {value: 'JobRunner'}}));
				await flushPromises();

				expect(element.shadowRoot.querySelector('[data-testid="run-priority"]')).not.toBeNull();
				expect(element.shadowRoot.querySelector('[data-testid="overlap-policy"]').value).toBe('Skip');
				expect(element.shadowRoot.querySelector('[data-testid="job-runner-note"]').textContent).toContain('every 15 minutes');
				let cronEditor = element.shadowRoot.querySelector('c-cron-expression-editor');
				expect(cronEditor.jobRunnerMode).toBe(true);
				expect(cronEditor.activeCheckIntervalMinutes).toBe(RUNNER_CHECK_INTERVAL_MINUTES);
				expect(element.shadowRoot.querySelector('[data-testid="next-run-preview"]').textContent).toContain('Next run:');
			});

			it('sends the mode, priority and policy on save and defaults to own mode', async() =>
			{
				getJobRunnerState.mockResolvedValue({isActive: false, checkIntervalMinutes: null, canManage: true});
				getParameterDefinitions.mockResolvedValue(null);
				saveRecord.mockResolvedValue('a0X000000000001AAA');
				let element = mountEditor();
				await waitForTheReadsToAnswer();
				element.shadowRoot.querySelector('[data-testid="scheduler-name"]').dispatchEvent(new CustomEvent('change', {detail: {value: 'A job'}}));
				element.shadowRoot.querySelector('[data-testid="class-name"]').dispatchEvent(new CustomEvent('classchange', {detail: {value: 'SCHED_PurgeRecords'}}));
				element.shadowRoot.querySelector('[data-testid="execution-mode"]').dispatchEvent(new CustomEvent('change', {detail: {value: 'JobRunner'}}));
				await flushPromises();
				element.shadowRoot.querySelector('[data-testid="run-priority"]').dispatchEvent(new CustomEvent('change', {detail: {value: '2'}}));
				element.shadowRoot.querySelector('[data-testid="overlap-policy"]').dispatchEvent(new CustomEvent('change', {detail: {value: 'Allow'}}));
				await flushPromises();

				element.shadowRoot.querySelector('[data-testid="save-button"]').click();
				await flushPromises();

				let request = JSON.parse(saveRecord.mock.calls[0][0].requestJson);
				expect(request.executionMode).toBe('JobRunner');
				expect(request.runPriority).toBe(2);
				expect(request.overlapPolicy).toBe('Allow');
				expect(mockRedirectToRecordPage).toHaveBeenCalledWith('a0X000000000001AAA');
			});

			it('defaults a new job to its own scheduled job, with no runner fields and no preview', async() =>
			{
				getJobRunnerState.mockResolvedValue({isActive: true, checkIntervalMinutes: RUNNER_CHECK_INTERVAL_MINUTES, canManage: true});
				let element = mountEditor();
				await flushPromises();
				await waitForTheReadsToAnswer();

				expect(element.shadowRoot.querySelector('[data-testid="execution-mode"]').value).toBe('OwnScheduledJob');
				expect(element.shadowRoot.querySelector('[data-testid="run-priority"]')).toBeNull();
				expect(element.shadowRoot.querySelector('[data-testid="overlap-policy"]')).toBeNull();
				expect(element.shadowRoot.querySelector('[data-testid="next-run-preview"]')).toBeNull();
				expect(element.shadowRoot.querySelector('[data-testid="job-runner-permission-note"]')).toBeNull();
				expect(element.shadowRoot.querySelector('c-cron-expression-editor').jobRunnerMode).toBe(false);
			});
		});

		it('refuses a class name that cannot be scheduled without a toast', async() =>
		{
			getJobRunnerState.mockResolvedValue({isActive: false, checkIntervalMinutes: null, canManage: true});
			getSchedulableClasses.mockResolvedValue({classNames: ['SCHED_PurgeRecords'], hasCustomResolver: true});
			getParameterDefinitions.mockRejectedValue(new Error('Unable to resolve type for class "SCHED_NoSuchClass".'));
			let element = mountEditor();
			await flushPromises();

			element.shadowRoot.querySelector('[data-testid="class-name"]').dispatchEvent(new CustomEvent('classchange', {detail: {value: 'SCHED_NoSuchClass'}}));
			await flushPromises();

			expect(element.shadowRoot.querySelector('[data-testid="class-name"]').errorMessage).not.toBe('');
			expect(mockShowErrorToast).not.toHaveBeenCalled();
		});

		describe('the class field', () =>
		{
			const searchSchedulableClassNames = require('@salesforce/apex/CTRL_ScheduledJob.searchSchedulableClassNames').default;
			const checkSchedulableClassName = require('@salesforce/apex/CTRL_ScheduledJob.checkSchedulableClassName').default;
			const classFieldOf = (element) => findByTestId(element, 'class-name');

			const mountWithResolver = async() =>
			{
				getJobRunnerState.mockResolvedValue({isActive: false, checkIntervalMinutes: null, canManage: true});
				getSchedulableClasses.mockResolvedValueOnce({classNames: [LISTED_CLASS_NAME], hasCustomResolver: true});
				let element = mountEditor();
				await waitForTheReadsToAnswer();
				return classFieldOf(element);
			};

			it('shows the running note in the class field while a search is out', async() =>
			{
				searchSchedulableClassNames.mockReturnValueOnce(neverAnswers());
				let classField = await mountWithResolver();
				await typeIntoClassFieldAndWaitForThePause(classField, SEARCH_TERM);
				expect(searchSchedulableClassNames).toHaveBeenCalledWith({searchTerm: SEARCH_TERM, excludedClassNames: [LISTED_CLASS_NAME]});
				expect(classField.searchNotes).toEqual([CLASS_FIELD_TEXTS.running]);
				expect(renderedClassFieldNotes(classField)).toEqual([CLASS_FIELD_TEXTS.running]);
			});

			it('shows the more-matches note in the class field when the search says more classes match', async() =>
			{
				searchSchedulableClassNames.mockResolvedValueOnce({classNames: [], hasMoreMatches: true});
				let classField = await mountWithResolver();
				await typeIntoClassFieldAndWaitForThePause(classField, SEARCH_TERM);
				const shownNotes = renderedClassFieldNotes(classField);
				expect(shownNotes).toEqual([CLASS_FIELD_TEXTS.moreMatches]);
				expect(classField.searchNotes).toEqual(shownNotes);
			});

			it('shows why a typed name is refused under the class field', async() =>
			{
				getParameterDefinitions.mockRejectedValueOnce(new Error(`Unable to resolve type for class "${REFUSED_CLASS_NAME}".`));
				checkSchedulableClassName.mockResolvedValueOnce({outcome: 'NOT_FOUND', compileError: null});
				let classField = await mountWithResolver();
				classField.dispatchEvent(new CustomEvent('classchange', {detail: {value: REFUSED_CLASS_NAME}}));
				await flushPromises();
				const refusal = classNameRefusal('notFound', REFUSED_CLASS_NAME);
				expect(classField.errorMessage).toBe(refusal);
				expect(classField.shadowRoot.querySelector('[data-testid="class-name-error"]').textContent).toBe(refusal);
			});

			it('shows the checking line and the spinner in the class field while a typed name is checked', async() =>
			{
				getParameterDefinitions.mockReturnValueOnce(neverAnswers());
				let classField = await mountWithResolver();
				classField.dispatchEvent(new CustomEvent('classchange', {detail: {value: REFUSED_CLASS_NAME}}));
				await flushPromises();
				expect(classField.shadowRoot.querySelector('[data-testid="class-field-spinner"]')).not.toBeNull();
				expect(classField.shadowRoot.querySelector('[data-testid="class-name-checking"]').textContent).toBe(CLASS_FIELD_TEXTS.checking);
				expect(classField.isLoading).toBe(true);
				expect(classField.checkingMessage).toBe(CLASS_FIELD_TEXTS.checking);
			});
		});
	});

	describe('instance behavior', () =>
	{
		describe('wiredRecord', () =>
		{
			it('shows error toast on wire error', () =>
			{
				let context = createMockContext();
				prototype.wiredRecord.call(context, {error: {message: 'Error'}});
				expect(context.showErrorToast).toHaveBeenCalledWith('mock error detail');
			});

			it('uses fallback message when reduceErrors returns empty on wire error', () =>
			{
				utilitySystem.reduceErrors.mockReturnValueOnce('');
				let context = createMockContext();
				prototype.wiredRecord.call(context, {error: {message: 'Error'}});
				expect(context.showErrorToast).toHaveBeenCalledWith(LOAD_RECORD_FAILED);
			});
		});

		describe('loadParameterDefinitions', () =>
		{
			it('refuses a class name at the field without a toast', async() =>
			{
				getParameterDefinitions.mockRejectedValue(new Error('Not found'));
				let context = createMockContext({parameterDefinitions: [{name: 'old'}]});
				await prototype.loadParameterDefinitions.call(context, 'BadClassName');
				expect(context.parameterDefinitions).toBeNull();
				expect(context.classNameError).not.toBe('');
				expect(context.showErrorToast).not.toHaveBeenCalled();
			});
		});

		describe('handleSave', () =>
		{
			const saveEditor = (overrides = {}) => saveFrom(prototype, createMockContext, overrides);

			it('redirects to the saved record', async() =>
			{
				saveRecord.mockResolvedValue('a00000000000001');
				let context = await saveEditor();
				expect(context.redirectToRecordPage).toHaveBeenCalledWith('a00000000000001');
			});

			it('invalidates LDS cache before redirecting', async() =>
			{
				saveRecord.mockResolvedValue('a00000000000001');
				await saveEditor();
				expect(notifyRecordUpdateAvailable).toHaveBeenCalledWith([{recordId: 'a00000000000001'}]);
			});

			it('invalidates LDS cache with new record ID in create mode', async() =>
			{
				saveRecord.mockResolvedValue('a00000000000NEW');
				await saveEditor({recordId: undefined});
				expect(notifyRecordUpdateAvailable).toHaveBeenCalledWith([{recordId: 'a00000000000NEW'}]);
			});

			it('shows success toast with create message in create mode', async() =>
			{
				saveRecord.mockResolvedValue('a00000000000NEW');
				let context = await saveEditor({recordId: undefined, schedulerName: 'Test', cronExpression: '0 0 * * * ?'});
				expect(context.showSuccessToast).toHaveBeenCalledWith(CREATED);
				expect(context.redirectToRecordPage).toHaveBeenCalledWith('a00000000000NEW');
			});

			it('shows success toast with edit message in edit mode', async() =>
			{
				saveRecord.mockResolvedValue('a00000000000001');
				let context = await saveEditor();
				expect(context.showSuccessToast).toHaveBeenCalledWith(SAVED);
			});

			it('shows error toast on save failure', async() =>
			{
				saveRecord.mockRejectedValue(new Error('Save failed'));
				let context = await saveEditor();
				expect(context.showErrorToast).toHaveBeenCalledWith('mock error detail');
				expect(context.redirectToRecordPage).not.toHaveBeenCalled();
			});

			it('shows fallback error when reduceErrors fails', async() =>
			{
				utilitySystem.reduceErrors.mockImplementationOnce(() =>
				{
					throw new Error('reduce failed');
				});
				saveRecord.mockRejectedValue(new Error('Save failed'));
				let context = await saveEditor();
				expect(context.showErrorToast).toHaveBeenCalledWith(SAVE_FAILED);
			});

			it('shows fallback error when reduceErrors returns empty', async() =>
			{
				utilitySystem.reduceErrors.mockReturnValueOnce('');
				saveRecord.mockRejectedValue(new Error('Save failed'));
				let context = await saveEditor();
				expect(context.showErrorToast).toHaveBeenCalledWith(SAVE_FAILED);
			});

			it('uses recordId as fallback when saveRecord returns null', async() =>
			{
				saveRecord.mockResolvedValue(null);
				let context = await saveEditor();
				expect(context.redirectToRecordPage).toHaveBeenCalledWith('a00000000000001');
			});
		});

		describe('handleCancel', () =>
		{
			it('navigates back', () =>
			{
				let originalBack = window.history.back;
				window.history.back = jest.fn();
				let context = createMockContext();
				prototype.handleCancel.call(context);
				expect(window.history.back).toHaveBeenCalled();
				window.history.back = originalBack;
			});
		});

		describe('job runner mode', () =>
		{
			const createRunnerContext = (overrides = {}) =>
			{
				let context = createMockContext({
					executionMode: 'OwnScheduledJob',
					runPriority: '',
					overlapPolicy: 'Skip',
					jobRunnerState: {isActive: false, checkIntervalMinutes: null, canManage: false},
					jobRunnerReadStatus: 'Answered',
					nextRunPreview: '',
					nextRunPreviewRequest: 0, ...overrides
				});
				// The context is a plain object, so the getter the other getters read is taken from the component.
				Object.defineProperty(context, 'hasJobRunnerAnswer', {get: () => getGetter('hasJobRunnerAnswer').call(context)});
				return context;
			};

			it('keeps the runner option available to a user who may manage the runner', () =>
			{
				let context = createRunnerContext({jobRunnerState: {isActive: true, checkIntervalMinutes: RUNNER_CHECK_INTERVAL_MINUTES, canManage: true}});
				Object.defineProperty(context, 'isJobRunnerMode', {get: () => false});
				expect(getGetter('isExecutionModeDisabled').call(context)).toBe(false);
				expect(getGetter('showPermissionNote').call(context)).toBe(false);
			});

			it('leaves a job already on the runner editable even without the permission', () =>
			{
				let context = createRunnerContext({executionMode: 'JobRunner'});
				Object.defineProperty(context, 'isJobRunnerMode', {get: () => true});
				expect(getGetter('isExecutionModeDisabled').call(context)).toBe(false);
				expect(getGetter('showPermissionNote').call(context)).toBe(true);
			});

			it('reads the mode from the record and defaults each runner field when the record leaves it blank', () =>
			{
				getFieldValue.mockReturnValue(null);
				let context = createRunnerContext({executionMode: 'JobRunner', runPriority: '7', overlapPolicy: 'Allow'});
				prototype.wiredRecord.call(context, {data: {fields: {}}});
				expect(context.executionMode).toBe('OwnScheduledJob');
				expect(context.runPriority).toBe('');
				expect(context.overlapPolicy).toBe('Skip');
				expect(context.refreshNextRunPreview).toHaveBeenCalled();
			});

			it('reads the saved mode, priority and policy from the record', () =>
			{
				const savedRunPriority = 4;
				const savedRunnerFields = {
					'ScheduledJob__c.ExecutionMode__c': 'JobRunner', 'ScheduledJob__c.RunPriority__c': savedRunPriority, 'ScheduledJob__c.OverlapPolicy__c': 'Allow'
				};
				getFieldValue.mockImplementation((record, field) => savedRunnerFields[field] ?? null);
				let context = createRunnerContext();
				prototype.wiredRecord.call(context, {data: {fields: {}}});
				expect(context.executionMode).toBe('JobRunner');
				expect(context.runPriority).toBe(savedRunPriority);
				expect(context.overlapPolicy).toBe('Allow');
				getFieldValue.mockReset();
			});

			it('names how often an active runner checks', () =>
			{
				let context = createRunnerContext({jobRunnerState: {isActive: true, checkIntervalMinutes: SLOWER_RUNNER_CHECK_INTERVAL_MINUTES, canManage: true}});
				expect(getGetter('jobRunnerNote').call(context)).toContain('every 30 minutes');
				expect(getGetter('activeCheckIntervalMinutes').call(context)).toBe(SLOWER_RUNNER_CHECK_INTERVAL_MINUTES);
			});

			it('offers both overlap policies and says the preview is unavailable until there is one', () =>
			{
				let context = createRunnerContext();
				expect(getGetter('overlapPolicyOptions').call(context).map((option) => option.value)).toEqual([
					'Skip',
					'Allow'
				]);
				expect(getGetter('nextRunPreviewLabel').call(context)).toBe('Next run: not available until the expression is valid');
			});

			it('shows the previewed instant once the controller answers', () =>
			{
				let context = createRunnerContext({nextRunPreview: '2026-09-11T14:15:00.000Z'});
				expect(getGetter('nextRunPreviewLabel').call(context)).toContain('Next run: ');
				expect(getGetter('nextRunPreviewLabel').call(context)).not.toBe('Next run: not available until the expression is valid');
			});

			it('previews the next run again once the user time zone has arrived', async() =>
			{
				// The time zone and the record arrive independently, so the first preview can be computed
				// before the zone is known; the zone's arrival has to ask for it again.
				getUserTimezone.mockResolvedValueOnce('America/New_York');
				let context = createRunnerContext();

				await prototype.loadUserTimezone.call(context);

				expect(context.userTimezone).toBe('America/New_York');
				expect(context.refreshNextRunPreview).toHaveBeenCalled();
			});

			it('previews the next run only for a valid expression on the runner', async() =>
			{
				previewNextRun.mockResolvedValueOnce('2026-09-11T14:15:00.000Z');
				let context = createRunnerContext({cronExpression: '0 */15 * * * ?', cronIsValid: true, recordId: undefined, userTimezone: 'UTC'});
				Object.defineProperty(context, 'isJobRunnerMode', {get: () => true});
				await prototype.refreshNextRunPreview.call(context);
				expect(previewNextRun).toHaveBeenCalledWith({cronExpression: '0 */15 * * * ?', timezone: 'UTC'});
				expect(context.nextRunPreview).toBe('2026-09-11T14:15:00.000Z');
			});

			it('previews the next run in the job time zone when editing a job', async() =>
			{
				previewNextRun.mockResolvedValueOnce('2026-09-11T05:15:00.000Z');
				let context = createRunnerContext({
					cronExpression: '0 */15 * * * ?', cronIsValid: true, recordId: 'a0X000000000001AAA', userTimezone: 'UTC', recordTimezone: 'Asia/Tokyo'
				});
				Object.defineProperty(context, 'isJobRunnerMode', {get: () => true});
				await prototype.refreshNextRunPreview.call(context);
				expect(previewNextRun).toHaveBeenCalledWith({cronExpression: '0 */15 * * * ?', timezone: 'Asia/Tokyo'});
			});

			it('clears the preview in own mode, for an invalid expression and when the controller fails', async() =>
			{
				let ownMode = createRunnerContext({cronExpression: '0 0 2 * * ?', nextRunPreview: 'stale'});
				Object.defineProperty(ownMode, 'isJobRunnerMode', {get: () => false});
				await prototype.refreshNextRunPreview.call(ownMode);
				expect(ownMode.nextRunPreview).toBe('');

				let invalid = createRunnerContext({cronExpression: 'nonsense', cronIsValid: false, nextRunPreview: 'stale'});
				Object.defineProperty(invalid, 'isJobRunnerMode', {get: () => true});
				await prototype.refreshNextRunPreview.call(invalid);
				expect(invalid.nextRunPreview).toBe('');

				previewNextRun.mockRejectedValueOnce(new Error('unreadable'));
				let failing = createRunnerContext({cronExpression: '0 */15 * * * ?', cronIsValid: true, nextRunPreview: 'stale'});
				Object.defineProperty(failing, 'isJobRunnerMode', {get: () => true});
				await prototype.refreshNextRunPreview.call(failing);
				expect(failing.nextRunPreview).toBe('');
			});

			it('keeps the answer for the latest expression when an earlier answer arrives last', async() =>
			{
				let answerEarlierRequest;
				previewNextRun.mockReturnValueOnce(new Promise((resolve) =>
				{
					answerEarlierRequest = resolve;
				}));
				previewNextRun.mockResolvedValueOnce(LATER_NEXT_RUN);
				let context = createRunnerContext({cronExpression: '0 */15 * * * ?', cronIsValid: true, userTimezone: 'UTC'});
				Object.defineProperty(context, 'isJobRunnerMode', {get: () => true});

				let earlierRefresh = prototype.refreshNextRunPreview.call(context);
				context.cronExpression = '0 0 * * * ?';
				await prototype.refreshNextRunPreview.call(context);
				answerEarlierRequest(EARLIER_NEXT_RUN);
				await earlierRefresh;

				expect(context.nextRunPreview).toBe(LATER_NEXT_RUN);
			});

			it('drops an answer that arrives after the expression became one with no preview', async() =>
			{
				let answerEarlierRequest;
				previewNextRun.mockReturnValueOnce(new Promise((resolve) =>
				{
					answerEarlierRequest = resolve;
				}));
				let context = createRunnerContext({cronExpression: '0 */15 * * * ?', cronIsValid: true, userTimezone: 'UTC'});
				Object.defineProperty(context, 'isJobRunnerMode', {get: () => true});

				let earlierRefresh = prototype.refreshNextRunPreview.call(context);
				context.cronIsValid = false;
				await prototype.refreshNextRunPreview.call(context);
				answerEarlierRequest('2026-09-11T14:15:00.000Z');
				await earlierRefresh;

				expect(context.nextRunPreview).toBe('');
			});

			it('blanks the preview when the controller answers with nothing', async() =>
			{
				previewNextRun.mockResolvedValueOnce(null);
				let context = createRunnerContext({cronExpression: '0 */15 * * * ?', cronIsValid: true, nextRunPreview: 'stale'});
				Object.defineProperty(context, 'isJobRunnerMode', {get: () => true});
				await prototype.refreshNextRunPreview.call(context);
				expect(context.nextRunPreview).toBe('');
			});

			it('refreshes the preview when the mode or the expression changes', () =>
			{
				let context = createRunnerContext();
				prototype.handleExecutionModeChange.call(context, {detail: {value: 'JobRunner'}});
				expect(context.executionMode).toBe('JobRunner');
				expect(context.refreshNextRunPreview).toHaveBeenCalled();

				let cronContext = createRunnerContext();
				prototype.handleCronChange.call(cronContext, {detail: {value: '0 */15 * * * ?', isValid: true}});
				expect(cronContext.refreshNextRunPreview).toHaveBeenCalled();
			});

			it('keeps the priority and the policy the user picks', () =>
			{
				let context = createRunnerContext();
				prototype.handleRunPriorityChange.call(context, {detail: {value: '2'}});
				prototype.handleOverlapPolicyChange.call(context, {detail: {value: 'Allow'}});
				expect(context.runPriority).toBe('2');
				expect(context.overlapPolicy).toBe('Allow');
			});

			it('sends a blank priority as nothing at all', async() =>
			{
				saveRecord.mockResolvedValue('a0X000000000001AAA');
				let context = createRunnerContext({schedulerName: 'A job', className: 'SCHED_PurgeRecords', cronExpression: '0 0 2 * * ?'});
				Object.defineProperty(context, 'hasParameterDefinitions', {get: () => false});
				Object.defineProperty(context, 'isCreateMode', {get: () => true});
				await prototype.handleSave.call(context);
				let request = JSON.parse(saveRecord.mock.calls[0][0].requestJson);
				expect(request.runPriority).toBeNull();
				expect(request.executionMode).toBe('OwnScheduledJob');
				expect(request.overlapPolicy).toBe('Skip');
			});
		});
	});

	describe('template structure', () =>
	{
		it('renders the form in a lightning-card with Save and Cancel in its footer', () =>
		{
			let template = readBundleTemplate('scheduledJobEditor');
			expect(template).toContain('lightning-card');
			expect(template).toContain('slot="footer"');
		});
	});
});
