// SPDX-License-Identifier: Apache-2.0
/**
 * @description Support shared by the Jest suites of the scheduled job form and of the two editors built on it. It
 *              lives under __tests__/fixtures, the folder the Jest configuration leaves out of the test run, so it
 *              can be imported by a suite without being one.
 *
 * @author Jason van Beukering
 *
 * @date October 2026, November 2026
 */
/* global __dirname */
const fs = require('fs');
const path = require('path');

/**
 * @description The shipped text of the ClassNameNotSchedulable label, which the mock below resolves the label to. The
 *              name starts with "mock" so a jest.mock factory may read it; it is test copy, not text a subscriber sees.
 *
 * @type {string}
 */
		// eslint-disable-next-line kerndx/no-hardcoded-user-text
const mockClassNameNotSchedulableText = 'No class named {0} can be scheduled. Check the spelling, that the class is deployed to this org, and that it implements Schedulable.';

/**
 * @description The shipped text of the ScheduleWithTimezone label, which the mock below resolves the label to.
 *
 * @type {string}
 */
		// eslint-disable-next-line kerndx/no-hardcoded-user-text
const mockScheduleWithTimezoneText = 'Schedule ({0})';

/**
 * @description The shipped texts of the class field labels, which the mocks below resolve the labels to. The name starts
 *              with "mock" so a jest.mock factory may read it; it is test copy, not text a subscriber sees.
 *
 * @type {Object}
 */
/* eslint-disable kerndx/no-hardcoded-user-text -- the shipped label texts, so the suites assert what a user reads */
const mockClassFieldTexts = {
	notFound: 'No Apex class is named {0}.',
	notReachable: 'KernDX cannot see {0}. Make the class global, or register a type resolver.',
	doesNotCompile: '{0} does not compile: {1}',
	notSchedulableOrAbstract: '{0} cannot be scheduled. The class does not implement Schedulable, or it is abstract.',
	running: 'Looking for more classes…',
	moreMatches: 'More classes match. Keep typing to narrow the search.',
	loading: 'Loading classes…',
	checking: 'Checking class…',
	nothingToSuggest: 'Nothing to suggest. Press Enter to check this name.'
};
/* eslint-enable kerndx/no-hardcoded-user-text */

/**
 * @description The class field texts the suites assert, as the labels resolve in these tests.
 *
 * @type {Object}
 */
export const CLASS_FIELD_TEXTS = mockClassFieldTexts;

/**
 * @description The fields a form holds when it is ready to save: a name, a class and a valid expression.
 *
 * @type {Object}
 */
export const READY_TO_SAVE = {schedulerName: 'Job', className: 'SCHED_Test', cronExpression: '0 0 12 * * ?'};

/**
 * @description Registers the virtual modules both editors import and the suites program: the six Apex methods of
 *              the shared form, the record fields it reads, and the labels whose shipped text the assertions read. Call
 *              it before either component is required. Until a test says otherwise, the open read answers no class
 *              and a registered type resolver, a search finds nothing, and a check of a class name answers nothing.
 */
export function registerScheduledJobFormMocks()
{
	jest.mock('@salesforce/apex/CTRL_ScheduledJob.getSchedulableClasses', () => ({default: jest.fn(() => Promise.resolve({classNames: [], hasCustomResolver: true}))}),
			{virtual: true});
	jest.mock('@salesforce/apex/CTRL_ScheduledJob.searchSchedulableClassNames', () => ({default: jest.fn(() => Promise.resolve({classNames: [], hasMoreMatches: false}))}),
			{virtual: true});
	jest.mock('@salesforce/apex/CTRL_ScheduledJob.checkSchedulableClassName', () => ({default: jest.fn(() => Promise.resolve(null))}), {virtual: true});
	jest.mock('@salesforce/apex/CTRL_ScheduledJob.getParameterDefinitions', () => ({default: jest.fn()}), {virtual: true});
	jest.mock('@salesforce/apex/CTRL_ScheduledJob.getUserTimezone', () => ({default: jest.fn()}), {virtual: true});
	jest.mock('@salesforce/apex/CTRL_ScheduledJob.saveRecord', () => ({default: jest.fn()}), {virtual: true});

	jest.mock('@salesforce/schema/ScheduledJob__c.SchedulerName__c', () => ({default: 'ScheduledJob__c.SchedulerName__c'}), {virtual: true});
	jest.mock('@salesforce/schema/ScheduledJob__c.ClassName__c', () => ({default: 'ScheduledJob__c.ClassName__c'}), {virtual: true});
	jest.mock('@salesforce/schema/ScheduledJob__c.CronExpression__c', () => ({default: 'ScheduledJob__c.CronExpression__c'}), {virtual: true});
	jest.mock('@salesforce/schema/ScheduledJob__c.IsActive__c', () => ({default: 'ScheduledJob__c.IsActive__c'}), {virtual: true});
	jest.mock('@salesforce/schema/ScheduledJob__c.Description__c', () => ({default: 'ScheduledJob__c.Description__c'}), {virtual: true});
	jest.mock('@salesforce/schema/ScheduledJob__c.Parameters__c', () => ({default: 'ScheduledJob__c.Parameters__c'}), {virtual: true});
	jest.mock('@salesforce/schema/ScheduledJob__c.Timezone__c', () => ({default: 'ScheduledJob__c.Timezone__c'}), {virtual: true});

	// The two labels resolve to their shipped text so the heading's interpolation and the refusal under the class
	// field can be asserted as a subscriber reads them, rather than as the default 'c.X' stub.
	jest.mock('@salesforce/label/c.ScheduledJob_ScheduleWithTimezone', () => ({default: mockScheduleWithTimezoneText}), {virtual: true});
	jest.mock('@salesforce/label/c.ScheduledJob_ClassNameNotSchedulable', () => ({default: mockClassNameNotSchedulableText}), {virtual: true});
	jest.mock('@salesforce/label/c.ScheduledJob_ClassNameNotFound', () => ({default: mockClassFieldTexts.notFound}), {virtual: true});
	jest.mock('@salesforce/label/c.ScheduledJob_ClassNameNotReachable', () => ({default: mockClassFieldTexts.notReachable}), {virtual: true});
	jest.mock('@salesforce/label/c.ScheduledJob_ClassNameDoesNotCompile', () => ({default: mockClassFieldTexts.doesNotCompile}), {virtual: true});
	jest.mock('@salesforce/label/c.ScheduledJob_ClassNameNotSchedulableOrAbstract', () => ({default: mockClassFieldTexts.notSchedulableOrAbstract}), {virtual: true});
	jest.mock('@salesforce/label/c.ScheduledJob_ClassSearchRunningNote', () => ({default: mockClassFieldTexts.running}), {virtual: true});
	jest.mock('@salesforce/label/c.ScheduledJob_ClassSearchMoreMatchesNote', () => ({default: mockClassFieldTexts.moreMatches}), {virtual: true});
	jest.mock('@salesforce/label/c.ScheduledJob_ClassListLoadingNote', () => ({default: mockClassFieldTexts.loading}), {virtual: true});
	jest.mock('@salesforce/label/c.ScheduledJob_ClassNameCheckingNote', () => ({default: mockClassFieldTexts.checking}), {virtual: true});
	jest.mock('@salesforce/label/c.ScheduledJob_ClassSearchNothingToSuggestNote', () => ({default: mockClassFieldTexts.nothingToSuggest}), {virtual: true});
}

/**
 * @description The refusal the class field shows for a class name, from the label the check's answer selects.
 *
 * @param {string} textName The key of the label text in CLASS_FIELD_TEXTS.
 * @param {string} className The refused class name.
 * @param {string} compileError The first error line, for a class that does not compile.
 *
 * @return {string} The sentence with the class name, and the error line where it has one, filled in.
 */
export function classNameRefusal(textName, className, compileError = '')
{
	return mockClassFieldTexts[textName].replace('{0}', className).replace('{1}', compileError);
}

/**
 * @description The refusal the class field shows for a class name that cannot be scheduled.
 *
 * @param {string} className The refused class name.
 *
 * @return {string} The sentence with the class name filled in.
 */
export function classNameNotSchedulable(className)
{
	return mockClassNameNotSchedulableText.replace('{0}', className);
}

/**
 * @description Saves from a headless context built on a form ready to save, and returns that context for assertions on
 *              what the save sent and what followed it.
 *
 * @param {Object} prototype The component class prototype whose handleSave runs.
 * @param {Function} createMockContext The suite's context factory.
 * @param {Object} overrides State the test sets on top of the ready-to-save fields.
 * @param {boolean} hasParameterDefinitions Whether the context reports parameters to serialise.
 *
 * @return {Promise<Object>} The context the save ran on.
 */
export async function saveFrom(prototype, createMockContext, overrides = {}, hasParameterDefinitions = false)
{
	let context = createMockContext({...READY_TO_SAVE, ...overrides});
	Object.defineProperty(context, 'hasParameterDefinitions', {get: () => hasParameterDefinitions});
	Object.defineProperty(context, 'isCreateMode', {get: () => !context.recordId});
	await prototype.handleSave.call(context);
	return context;
}

/**
 * @description Lets pending promises settle, one microtask tick per iteration.
 *
 * @return {Promise<void>} Resolves after ten ticks: a refused class name waits for two reads in a row.
 */
export async function flushPromises()
{
	for(let index = 0; index < 10; index++)
	{
		// eslint-disable-next-line no-await-in-loop -- flush one microtask tick per iteration
		await Promise.resolve();
	}
}

/**
 * @description How long the class field waits after the last key before it asks for a search, in milliseconds.
 *
 * @type {number}
 */
export const SEARCH_PAUSE_MILLISECONDS = 300;

/**
 * @description A read that never answers, so a test can look at an editor while it waits.
 *
 * @return {Promise<void>} A promise that never settles.
 */
export function neverAnswers()
{
	return new Promise(() =>
	{
	});
}

/**
 * @description Types into the class field and lets its pause pass, so the field itself asks the editor for a search.
 *
 * @param {HTMLElement} classField The class field element.
 * @param {string} text The text to type.
 *
 * @return {Promise<void>} Resolves once the editor has handled the search request.
 */
export async function typeIntoClassFieldAndWaitForThePause(classField, text)
{
	jest.useFakeTimers();

	try
	{
		const input = classField.shadowRoot.querySelector('input[role="combobox"]');
		input.value = text;
		input.dispatchEvent(new CustomEvent('input'));
		jest.advanceTimersByTime(SEARCH_PAUSE_MILLISECONDS);
	}
	finally
	{
		jest.useRealTimers();
	}

	await flushPromises();
}

/**
 * @description The notes the class field shows under its suggestions, as rendered.
 *
 * @param {HTMLElement} classField The class field element.
 *
 * @return {string[]} The text of each note.
 */
export function renderedClassFieldNotes(classField)
{
	return Array.from(classField.shadowRoot.querySelectorAll('[data-testid="class-search-note"]')).map((note) => note.textContent);
}

/**
 * @description Finds a property's descriptor on a class prototype or on any class it extends, so a member the shared
 *              form declares is found through the editor built on it.
 *
 * @param {Object} prototype The component class prototype to start from.
 * @param {string} name The property name.
 *
 * @return {(PropertyDescriptor|undefined)} The descriptor, or undefined when no class in the chain declares it.
 */
export function findPropertyDescriptor(prototype, name)
{
	for(let current = prototype; current; current = Object.getPrototypeOf(current))
	{
		let descriptor = Object.getOwnPropertyDescriptor(current, name);

		if(descriptor)
		{
			return descriptor;
		}
	}

	return undefined;
}

/**
 * @description Reads a component bundle's template as text, for assertions on how the template is wired.
 *
 * @param {string} bundleName The bundle folder name, which is also the template's file name.
 *
 * @return {string} The template source.
 */
export function readBundleTemplate(bundleName)
{
	return fs.readFileSync(path.resolve(__dirname, '..', '..', '..', bundleName, bundleName + '.html'), 'utf8');
}

/**
 * @description Builds the plain context a prototype method is called on in a headless test: the shared form's state
 *              at its defaults, the shared form's save-path members as the real methods, so a call runs the real
 *              path, and the loaders as stubs the test programs. Whether the form creates a record, and the time zone
 *              the schedule is read in, are the real getters too, unless the test sets them.
 *
 * @param {Object} prototype The component class prototype whose real members the context borrows.
 * @param {Object} overrides State and stubs the test sets.
 *
 * @return {Object} The context.
 */
export function createFormContext(prototype, overrides = {})
{
	const context = {
		recordId: 'a00000000000001',
		schedulerName: '',
		className: '',
		classNameError: '',
		recordClassName: '',
		cronExpression: '',
		isActive: false,
		description: '',
		classOptions: [],
		parameterDefinitions: null,
		parameterValues: {},
		cronIsValid: true,
		isSaving: false,
		userTimezone: '',
		recordTimezone: '',
		lastLoadedClassName: undefined,
		parameterRequestNumber: 0,
		classSearchRequestNumber: 0,
		pendingClassSearchReads: 0,
		hasMoreClassMatches: false,
		isClassListLoading: false,
		isCheckingClassName: false,
		isClassSearchAvailable: false,
		unusableClassNames: new Set(),
		applyRecord: prototype.applyRecord,
		explainClassNameRefusal: prototype.explainClassNameRefusal,
		buildSaveRequest: prototype.buildSaveRequest,
		completeSave: prototype.completeSave,
		reportSaveFailure: prototype.reportSaveFailure,
		loadParameterDefinitions: jest.fn(),
		loadSchedulableClasses: jest.fn().mockResolvedValue(),
		loadUserTimezone: jest.fn().mockResolvedValue(), ...overrides
	};

	for(const getterName of [
		'isCreateMode',
		'scheduleTimezone'
	])
	{
		if(!Object.prototype.hasOwnProperty.call(overrides, getterName))
		{
			Object.defineProperty(context, getterName, {get: findPropertyDescriptor(prototype, getterName).get, configurable: true});
		}
	}

	return context;
}
