// SPDX-License-Identifier: Apache-2.0
/**
 * @description Jest unit tests for the scheduledJobClassPicker LWC component: what it suggests, the name it emits for a
 *              picked or typed class, the keyboard, and the error under the field.
 *
 * @author Jason van Beukering
 * @date October 2026, November 2026
 */
import {createElement} from 'lwc';
import ScheduledJobClassPicker, {compareClassNames, findListedClassName} from 'c/scheduledJobClassPicker';

/* eslint-disable kerndx/no-hardcoded-user-text -- the shipped label texts, so the suite asserts what a user reads */
const RUNNING_TEXT = 'Looking for more classes…';
const LOADING_TEXT = 'Loading classes…';
const NOTHING_TO_SUGGEST_TEXT = 'Nothing to suggest. Press Enter to check this name.';
const MORE_MATCHES_TEXT = 'More classes match. Keep typing to narrow the search.';
const CHECKING_TEXT = 'Checking class…';

// The labels the picker shows resolve to their shipped text, so the notes are asserted as a user reads them. The texts
// are written in the factories because jest moves these calls above the constants.
jest.mock('@salesforce/label/c.ScheduledJob_ClassSearchRunningNote', () => ({default: 'Looking for more classes…'}), {virtual: true});
jest.mock('@salesforce/label/c.ScheduledJob_ClassListLoadingNote', () => ({default: 'Loading classes…'}), {virtual: true});
jest.mock('@salesforce/label/c.ScheduledJob_ClassSearchNothingToSuggestNote', () => ({default: 'Nothing to suggest. Press Enter to check this name.'}), {virtual: true});
/* eslint-enable kerndx/no-hardcoded-user-text */

/**
 * @description How long the field waits after the last key before it asks for a search, in milliseconds.
 *
 * @type {number}
 */
const SEARCH_PAUSE_MILLISECONDS = 300;

const LISTED_NAMES = [
	'kern.SCHED_DeactivateUsers',
	'kern.SCHED_PurgeRecords',
	'SCHED_SubscriberJob'
];
const OPTIONS = LISTED_NAMES.map((name) => ({label: name, value: name}));
const UNLISTED_NAME = 'FastStart_ScheduledJob_DEMO';
const REFUSAL = 'No class named SCHED_NoSuchClass can be scheduled.';

function createPicker(properties = {})
{
	const element = createElement('c-scheduled-job-class-picker', {is: ScheduledJobClassPicker});
	Object.assign(element, {label: 'Class Name', placeholder: 'Type or select a class...', options: OPTIONS}, properties);
	document.body.appendChild(element);
	return element;
}

function inputOf(element)
{
	return element.shadowRoot.querySelector('input[role="combobox"]');
}

function suggestionsOf(element)
{
	return Array.from(element.shadowRoot.querySelectorAll('[role="option"]'));
}

function suggestedNames(element)
{
	return suggestionsOf(element).map((option) => option.dataset.value);
}

async function typeInto(element, text)
{
	const input = inputOf(element);
	input.value = text;
	input.dispatchEvent(new CustomEvent('input'));
	await Promise.resolve();
}

async function press(element, key)
{
	const event = new KeyboardEvent('keydown', {key, cancelable: true});
	inputOf(element).dispatchEvent(event);
	await Promise.resolve();
	return event;
}

async function leave(element, relatedTarget = null)
{
	const event = new CustomEvent('focusout');
	Object.defineProperty(event, 'relatedTarget', {value: relatedTarget});
	element.shadowRoot.querySelector('.slds-form-element').dispatchEvent(event);
	await Promise.resolve();
}

function listenForClassChange(element)
{
	const handler = jest.fn();
	element.addEventListener('classchange', handler);
	return handler;
}

function listenForClassSearch(element)
{
	const handler = jest.fn();
	element.addEventListener('classsearch', handler);
	return handler;
}

function notesOf(element)
{
	return Array.from(element.shadowRoot.querySelectorAll('[data-testid="class-search-note"]')).map((note) => note.textContent);
}

function emptyStateOf(element)
{
	return element.shadowRoot.querySelector('[data-testid="class-search-empty"]');
}

function spinnerOf(element)
{
	return element.shadowRoot.querySelector('[data-testid="class-field-spinner"]');
}

function errorLineOf(element)
{
	return element.shadowRoot.querySelector('[data-testid="class-name-error"]');
}

function isListOpen(element)
{
	return element.shadowRoot.querySelector('.slds-combobox').classList.contains('slds-is-open');
}

function notesBlockOf(element)
{
	return element.shadowRoot.querySelector('[data-spec-id="class-field-notes"]');
}

describe('c-scheduled-job-class-picker', () =>
{
	beforeEach(() =>
	{
		// jsdom lays nothing out, so it has no scrollIntoView; the field calls it on the highlighted row.
		Element.prototype.scrollIntoView = jest.fn();
	});

	afterEach(() =>
	{
		while(document.body.firstChild)
		{
			document.body.removeChild(document.body.firstChild);
		}
	});

	describe('findListedClassName', () =>
	{
		it.each([
			[
				'a listed name in another letter case',
				'KERN.sched_purgerecords',
				'kern.SCHED_PurgeRecords'
			],
			[
				'an unprefixed name that one listed name prefixes',
				'sched_purgerecords',
				'kern.SCHED_PurgeRecords'
			],
			[
				'an unprefixed listed name, before any prefixed one',
				'sched_subscriberjob',
				'SCHED_SubscriberJob'
			],
			[
				'an unlisted name, trimmed',
				`  ${UNLISTED_NAME}  `,
				UNLISTED_NAME
			],
			[
				'an unlisted prefixed name',
				'acme.SCHED_PurgeRecords',
				'acme.SCHED_PurgeRecords'
			],
			[
				'blank text',
				'   ',
				''
			],
			[
				'no text at all',
				undefined,
				''
			]
		])('returns the name to send for %s', (_case, typedName, expected) =>
		{
			expect(findListedClassName(typedName, LISTED_NAMES)).toBe(expected);
		});

		it('keeps an unprefixed name that two listed names prefix', () =>
		{
			expect(findListedClassName('SCHED_Job', [
				'kern.SCHED_Job',
				'acme.SCHED_Job'
			])).toBe('SCHED_Job');
		});
	});

	describe('compareClassNames', () =>
	{
		it('orders names by their whole text, namespace included, in any letter case', () =>
		{
			const names = [
				'zeta.SCHED_Archive',
				'SCHED_Backup',
				'acme.SCHED_Archive',
				'AccountJob',
				'SCHED_Archive',
				'acme.inner.accountJob2'
			];
			expect([...names].sort(compareClassNames)).toEqual([
				'AccountJob',
				'acme.inner.accountJob2',
				'acme.SCHED_Archive',
				'SCHED_Archive',
				'SCHED_Backup',
				'zeta.SCHED_Archive'
			]);
		});

		it('answers zero for the same name in another letter case', () =>
		{
			expect(compareClassNames('ACME.sched_archive', 'acme.SCHED_Archive')).toBe(0);
		});
	});

	describe('rendering', () =>
	{
		it('shows the label, the placeholder and a required marker when required', () =>
		{
			const element = createPicker({required: true});
			expect(element.shadowRoot.querySelector('label').textContent).toContain('Class Name');
			expect(element.shadowRoot.querySelector('abbr.slds-required')).not.toBeNull();
			expect(inputOf(element).placeholder).toBe('Type or select a class...');
			expect(inputOf(element).getAttribute('aria-required')).toBe('true');
		});

		it('shows no required marker when not required', () =>
		{
			const element = createPicker();
			expect(element.shadowRoot.querySelector('abbr.slds-required')).toBeNull();
			expect(inputOf(element).getAttribute('aria-required')).toBe('false');
		});

		it('suggests every listed class when opened with nothing typed', async() =>
		{
			const element = createPicker();
			inputOf(element).click();
			await Promise.resolve();
			expect(suggestedNames(element)).toEqual(LISTED_NAMES);
			expect(element.shadowRoot.querySelector('.slds-combobox').classList).toContain('slds-is-open');
			expect(inputOf(element).getAttribute('aria-expanded')).toBe('true');
			expect(inputOf(element).getAttribute('aria-haspopup')).toBe('listbox');
			expect(inputOf(element).hasAttribute('aria-activedescendant')).toBe(false);
		});

		it('suggests every listed class while the text is the chosen name', async() =>
		{
			const element = createPicker({value: 'kern.SCHED_PurgeRecords'});
			inputOf(element).click();
			await Promise.resolve();
			expect(inputOf(element).value).toBe('kern.SCHED_PurgeRecords');
			expect(suggestedNames(element)).toEqual(LISTED_NAMES);
		});

		it('narrows the suggestions to names holding the typed text, in any letter case', async() =>
		{
			const element = createPicker();
			await typeInto(element, 'PURGE');
			expect(suggestedNames(element)).toEqual(['kern.SCHED_PurgeRecords']);
		});

		it('opens the list with the empty state when something is typed, nothing matches and there is no note', async() =>
		{
			const element = createPicker({isSearchAvailable: false});
			await typeInto(element, 'zzz');
			expect(suggestedNames(element)).toEqual([]);
			expect(emptyStateOf(element).textContent).toBe(NOTHING_TO_SUGGEST_TEXT);
			expect(element.shadowRoot.querySelector('.slds-combobox').classList).toContain('slds-is-open');
			expect(inputOf(element).getAttribute('aria-expanded')).toBe('true');
		});

		it('shows the error under the field and marks the field invalid', () =>
		{
			const element = createPicker({errorMessage: REFUSAL});
			expect(element.shadowRoot.querySelector('[data-testid="class-name-error"]').textContent).toBe(REFUSAL);
			expect(element.shadowRoot.querySelector('.slds-form-element').classList).toContain('slds-has-error');
			expect(inputOf(element).getAttribute('aria-invalid')).toBe('true');
		});

		it('marks the field valid without an error', () =>
		{
			const element = createPicker();
			expect(element.shadowRoot.querySelector('.slds-form-element').classList).not.toContain('slds-has-error');
			expect(inputOf(element).getAttribute('aria-invalid')).toBe('false');
		});

		it('ignores options that are not a list, and options without a value', async() =>
		{
			const element = createPicker({options: 'not a list'});
			inputOf(element).click();
			await Promise.resolve();
			expect(suggestedNames(element)).toEqual([]);
			element.options = [
				null,
				{label: 'no value'},
				...OPTIONS
			];
			await Promise.resolve();
			expect(suggestedNames(element)).toEqual(LISTED_NAMES);
			expect(element.options).toEqual(OPTIONS);
		});

		it('shows an empty field for a missing value', () =>
		{
			const element = createPicker({value: null});
			expect(element.value).toBe('');
			expect(inputOf(element).value).toBe('');
		});
	});

	describe('committing a name', () =>
	{
		it('emits the picked suggestion, keeps the focus in the field and closes the list', async() =>
		{
			const element = createPicker();
			const classChange = listenForClassChange(element);
			inputOf(element).click();
			await Promise.resolve();
			const mouseDown = new CustomEvent('mousedown', {cancelable: true});
			element.shadowRoot.querySelector('[data-value="kern.SCHED_DeactivateUsers"]').dispatchEvent(mouseDown);
			await Promise.resolve();
			expect(mouseDown.defaultPrevented).toBe(true);
			expect(classChange).toHaveBeenCalledTimes(1);
			expect(classChange.mock.calls[0][0].detail.value).toBe('kern.SCHED_DeactivateUsers');
			expect(element.value).toBe('kern.SCHED_DeactivateUsers');
			expect(inputOf(element).getAttribute('aria-expanded')).toBe('false');
		});

		it('keeps the focus in the field and emits nothing when the list itself is pressed', async() =>
		{
			const element = createPicker();
			const classChange = listenForClassChange(element);
			await typeInto(element, 'sched');
			const mouseDown = new CustomEvent('mousedown', {cancelable: true, bubbles: true});
			element.shadowRoot.querySelector('[role="listbox"]').dispatchEvent(mouseDown);
			await Promise.resolve();
			expect(mouseDown.defaultPrevented).toBe(true);
			expect(classChange).not.toHaveBeenCalled();
			expect(inputOf(element).value).toBe('sched');
		});

		it('emits a typed name the list does not show, trimmed, on Enter', async() =>
		{
			const element = createPicker();
			const classChange = listenForClassChange(element);
			await typeInto(element, `  ${UNLISTED_NAME} `);
			const enter = await press(element, 'Enter');
			expect(enter.defaultPrevented).toBe(true);
			expect(classChange.mock.calls[0][0].detail.value).toBe(UNLISTED_NAME);
			expect(inputOf(element).value).toBe(UNLISTED_NAME);
		});

		it('emits the typed name in the list spelling when focus leaves the field', async() =>
		{
			const element = createPicker();
			const classChange = listenForClassChange(element);
			await typeInto(element, 'sched_deactivateusers');
			await leave(element);
			expect(classChange.mock.calls[0][0].detail.value).toBe('kern.SCHED_DeactivateUsers');
		});

		it('emits nothing while focus stays inside the field', async() =>
		{
			const element = createPicker();
			const classChange = listenForClassChange(element);
			await typeInto(element, 'sched');
			await leave(element, inputOf(element));
			expect(classChange).not.toHaveBeenCalled();
		});

		it('emits nothing when the name is the current one, and tidies the text', async() =>
		{
			const element = createPicker({value: 'kern.SCHED_PurgeRecords'});
			const classChange = listenForClassChange(element);
			await typeInto(element, ' kern.SCHED_PurgeRecords ');
			await leave(element);
			expect(classChange).not.toHaveBeenCalled();
			expect(inputOf(element).value).toBe('kern.SCHED_PurgeRecords');
		});

		it('emits an empty name when the text is cleared', async() =>
		{
			const element = createPicker({value: 'kern.SCHED_PurgeRecords'});
			const classChange = listenForClassChange(element);
			await typeInto(element, '');
			await leave(element);
			expect(classChange.mock.calls[0][0].detail.value).toBe('');
		});
	});

	describe('keyboard', () =>
	{
		it('moves down the suggestions and picks the highlighted one on Enter', async() =>
		{
			const element = createPicker();
			const classChange = listenForClassChange(element);
			await press(element, 'ArrowDown');
			await press(element, 'ArrowDown');
			expect(inputOf(element).getAttribute('aria-activedescendant')).toBe(suggestionsOf(element)[1].id);
			expect(suggestionsOf(element)[1].getAttribute('aria-selected')).toBe('true');
			expect(suggestionsOf(element)[0].getAttribute('aria-selected')).toBe('false');
			await press(element, 'Enter');
			expect(classChange.mock.calls[0][0].detail.value).toBe('kern.SCHED_PurgeRecords');
		});

		it('starts from the last suggestion on ArrowUp and stops at the first', async() =>
		{
			const element = createPicker();
			await press(element, 'ArrowUp');
			expect(suggestionsOf(element)[2].getAttribute('aria-selected')).toBe('true');
			await press(element, 'ArrowUp');
			await press(element, 'ArrowUp');
			await press(element, 'ArrowUp');
			expect(suggestionsOf(element)[0].getAttribute('aria-selected')).toBe('true');
		});

		it('highlights nothing when nothing matches, and Enter takes the typed text', async() =>
		{
			const element = createPicker();
			const classChange = listenForClassChange(element);
			await typeInto(element, 'zzz');
			await press(element, 'ArrowDown');
			expect(inputOf(element).hasAttribute('aria-activedescendant')).toBe(false);
			await press(element, 'Enter');
			expect(classChange.mock.calls[0][0].detail.value).toBe('zzz');
		});

		it('closes the list on Escape without taking the text', async() =>
		{
			const element = createPicker();
			const classChange = listenForClassChange(element);
			await typeInto(element, 'sched');
			await press(element, 'Escape');
			expect(inputOf(element).getAttribute('aria-expanded')).toBe('false');
			expect(classChange).not.toHaveBeenCalled();
			expect(inputOf(element).value).toBe('sched');
		});

		it('takes the typed text, not a highlighted suggestion, once the list is closed', async() =>
		{
			const element = createPicker();
			const classChange = listenForClassChange(element);
			await typeInto(element, 'purge');
			await press(element, 'ArrowDown');
			await press(element, 'Escape');
			await press(element, 'Enter');
			expect(classChange.mock.calls[0][0].detail.value).toBe('purge');
		});

		it('leaves other keys to the input', async() =>
		{
			const element = createPicker();
			const event = await press(element, 'a');
			expect(event.defaultPrevented).toBe(false);
		});

		it('keeps the highlighted name when a name arrives above it', async() =>
		{
			const element = createPicker();
			const classChange = listenForClassChange(element);
			await typeInto(element, 'sched');
			await press(element, 'ArrowDown');
			await press(element, 'ArrowDown');
			const highlightedRow = suggestionsOf(element)[1];
			expect(highlightedRow.dataset.value).toBe('kern.SCHED_PurgeRecords');

			element.options = [
				{label: 'AcmeSchedulerJob', value: 'kern.SCHED_AcmeJob'},
				...OPTIONS
			];
			await Promise.resolve();

			const rowAfter = suggestionsOf(element).find((row) => row.dataset.value === 'kern.SCHED_PurgeRecords');
			expect(suggestedNames(element)[0]).toBe('kern.SCHED_AcmeJob');
			expect(rowAfter.getAttribute('aria-selected')).toBe('true');
			expect(inputOf(element).getAttribute('aria-activedescendant')).toBe(rowAfter.id);
			await press(element, 'Enter');
			expect(classChange.mock.calls[0][0].detail.value).toBe('kern.SCHED_PurgeRecords');
		});

		it('commits the highlighted row on Tab without stopping the focus from moving, and the typed text when no row is highlighted', async() =>
		{
			const element = createPicker();
			const classChange = listenForClassChange(element);
			await typeInto(element, 'sched');
			await press(element, 'ArrowDown');
			const tabWithRow = await press(element, 'Tab');
			expect(tabWithRow.defaultPrevented).toBe(false);
			expect(classChange.mock.calls[0][0].detail.value).toBe('kern.SCHED_DeactivateUsers');

			await typeInto(element, UNLISTED_NAME);
			const tabWithoutRow = await press(element, 'Tab');
			expect(tabWithoutRow.defaultPrevented).toBe(false);
			expect(classChange.mock.calls[1][0].detail.value).toBe(UNLISTED_NAME);
			await leave(element);
			expect(classChange).toHaveBeenCalledTimes(2);
		});

		it('scrolls the highlighted row into view when the highlight moves, and not when it stays at the end', async() =>
		{
			const element = createPicker();
			const scrollIntoView = Element.prototype.scrollIntoView;
			await press(element, 'ArrowDown');
			await press(element, 'ArrowDown');
			expect(scrollIntoView).toHaveBeenCalledTimes(2);
			expect(scrollIntoView.mock.instances[1]).toBe(suggestionsOf(element)[1]);
			expect(scrollIntoView).toHaveBeenLastCalledWith({block: 'nearest'});

			await press(element, 'ArrowDown');
			await press(element, 'ArrowDown');
			expect(scrollIntoView).toHaveBeenCalledTimes(3);
			expect(scrollIntoView.mock.instances[2]).toBe(suggestionsOf(element)[2]);
		});

		it('checks a refused name again when it is typed again after a key hid the refusal', async() =>
		{
			const element = createPicker({value: 'SCHED_NoSuchClass', errorMessage: REFUSAL});
			const classChange = listenForClassChange(element);
			await typeInto(element, 'SCHED_NoSuch');
			await typeInto(element, 'SCHED_NoSuchClass');
			await press(element, 'Enter');
			expect(classChange).toHaveBeenCalledTimes(1);
			expect(classChange.mock.calls[0][0].detail.value).toBe('SCHED_NoSuchClass');

			await leave(element);
			expect(classChange).toHaveBeenCalledTimes(1);
		});

		it('does not check the refused name again when typing never hid the refusal', async() =>
		{
			const element = createPicker({value: 'SCHED_NoSuchClass', errorMessage: REFUSAL});
			const classChange = listenForClassChange(element);
			await typeInto(element, ' SCHED_NoSuchClass ');
			expect(errorLineOf(element).textContent).toBe(REFUSAL);
			await press(element, 'Enter');
			expect(classChange).not.toHaveBeenCalled();
		});
	});

	describe('searching as the user types', () =>
	{
		beforeEach(() =>
		{
			jest.useFakeTimers();
		});

		afterEach(() =>
		{
			jest.useRealTimers();
		});

		const waitForThePause = async() =>
		{
			jest.advanceTimersByTime(SEARCH_PAUSE_MILLISECONDS);
			await Promise.resolve();
		};

		// Lets the pause run out, and returns how many searches were sent a moment before it ended and when it ended.
		const countSearchesAroundThePause = async(classSearch) =>
		{
			jest.advanceTimersByTime(SEARCH_PAUSE_MILLISECONDS - 1);
			const countBefore = classSearch.mock.calls.length;
			await waitForThePause();
			return [
				countBefore,
				classSearch.mock.calls.length
			];
		};

		it('sends no search and shows no running note or spinner while a search is not available, and still shows the empty state', async() =>
		{
			const element = createPicker({isSearchAvailable: false});
			const classSearch = listenForClassSearch(element);
			await typeInto(element, 'zzz');
			expect(notesOf(element)).toEqual([]);
			expect(spinnerOf(element)).toBeNull();
			await waitForThePause();
			expect(classSearch).not.toHaveBeenCalled();
			expect(spinnerOf(element)).toBeNull();
			expect(emptyStateOf(element).textContent).toBe(NOTHING_TO_SUGGEST_TEXT);
		});

		it('starts the pause when a search becomes available while the text already asks for one, and sends the search once it has passed', async() =>
		{
			const element = createPicker({isSearchAvailable: false});
			const classSearch = listenForClassSearch(element);
			await typeInto(element, ' Acc ');
			element.isSearchAvailable = true;
			await Promise.resolve();
			expect(notesOf(element)).toEqual([RUNNING_TEXT]);
			expect(await countSearchesAroundThePause(classSearch)).toEqual([
				0,
				1
			]);
			expect(classSearch.mock.calls[0][0].detail.term).toBe('Acc');
		});

		it('sends the trimmed text once the pause has passed after the last key, and not before', async() =>
		{
			const element = createPicker();
			const classSearch = listenForClassSearch(element);
			await typeInto(element, 'Ac');
			jest.advanceTimersByTime(SEARCH_PAUSE_MILLISECONDS - 1);
			await typeInto(element, ' Acc ');
			const [countBefore, countAfter] = await countSearchesAroundThePause(classSearch);
			expect(countBefore).toBe(0);
			expect(countAfter).toBe(1);
			expect(classSearch.mock.calls[0][0].detail.term).toBe('Acc');
		});

		it('shows each note under the suggestions, and nothing when there is none', async() =>
		{
			const element = createPicker({
				searchNotes: [
					RUNNING_TEXT,
					MORE_MATCHES_TEXT
				]
			});
			inputOf(element).click();
			await Promise.resolve();
			expect(notesOf(element)).toEqual([
				RUNNING_TEXT,
				MORE_MATCHES_TEXT
			]);
			element.searchNotes = [];
			await Promise.resolve();
			expect(notesOf(element)).toEqual([]);
			element.searchNotes = null;
			await Promise.resolve();
			expect(notesOf(element)).toEqual([]);
		});

		it('opens the list to show the notes when no suggestion matches', async() =>
		{
			const element = createPicker({options: [], searchNotes: [LOADING_TEXT]});
			inputOf(element).click();
			await Promise.resolve();
			expect(suggestedNames(element)).toEqual([]);
			expect(notesOf(element)).toEqual([LOADING_TEXT]);
			expect(isListOpen(element)).toBe(true);
			expect(inputOf(element).getAttribute('aria-expanded')).toBe('true');
		});

		it('cancels a search still waiting for its pause when a name is chosen', async() =>
		{
			const element = createPicker();
			const classSearch = listenForClassSearch(element);
			await typeInto(element, 'purge');
			await press(element, 'ArrowDown');
			await press(element, 'Enter');
			expect(notesOf(element)).toEqual([]);
			expect(spinnerOf(element)).toBeNull();
			await waitForThePause();
			expect(classSearch).not.toHaveBeenCalled();
		});

		it('starts no search for the chosen name', async() =>
		{
			const element = createPicker();
			const classSearch = listenForClassSearch(element);
			inputOf(element).click();
			await Promise.resolve();
			const mouseDown = new CustomEvent('mousedown', {cancelable: true});
			element.shadowRoot.querySelector('[data-value="kern.SCHED_PurgeRecords"]').dispatchEvent(mouseDown);
			await waitForThePause();
			await typeInto(element, 'kern.SCHED_PurgeRecords');
			await waitForThePause();
			expect(inputOf(element).value).toBe('kern.SCHED_PurgeRecords');
			expect(classSearch).not.toHaveBeenCalled();
		});

		it('keeps a note out of the listbox and out of the scrolling element, in a polite live region apart from the line under the field', async() =>
		{
			const element = createPicker({searchNotes: [MORE_MATCHES_TEXT]});
			inputOf(element).click();
			await Promise.resolve();
			const note = element.shadowRoot.querySelector('[data-testid="class-search-note"]');
			const listbox = element.shadowRoot.querySelector('[role="listbox"]');
			const scrollingElement = element.shadowRoot.querySelector('.slds-dropdown_length-7');
			const notesRegion = note.closest('[aria-live]');
			const lineRegion = errorLineOf(element).closest('[aria-live]');
			expect(listbox.contains(note)).toBe(false);
			expect(scrollingElement.contains(note)).toBe(false);
			expect(notesRegion.getAttribute('aria-live')).toBe('polite');
			expect(lineRegion.getAttribute('aria-live')).toBe('polite');
			expect(notesRegion).not.toBe(lineRegion);
		});

		it('shows the empty state when something is typed, nothing matches and there is no note, and not while a note shows', async() =>
		{
			const element = createPicker({isSearchAvailable: false});
			await typeInto(element, 'zzz');
			expect(emptyStateOf(element).textContent).toBe(NOTHING_TO_SUGGEST_TEXT);
			element.searchNotes = [LOADING_TEXT];
			await Promise.resolve();
			expect(emptyStateOf(element)).toBeNull();
			expect(notesOf(element)).toEqual([LOADING_TEXT]);
		});

		it('stops showing the notes of the earlier search on each key, except Loading classes…, so the empty state shows again', async() =>
		{
			const element = createPicker({value: 'kern.SCHED_PurgeRecords'});
			element.addEventListener('classsearch', () =>
			{
				element.searchNotes = [MORE_MATCHES_TEXT];
			});
			await typeInto(element, 'zzz');
			await waitForThePause();
			expect(notesOf(element)).toEqual([MORE_MATCHES_TEXT]);

			await typeInto(element, 'z');
			expect(notesOf(element)).toEqual([]);
			expect(emptyStateOf(element).textContent).toBe(NOTHING_TO_SUGGEST_TEXT);

			element.searchNotes = [
				LOADING_TEXT,
				MORE_MATCHES_TEXT
			];
			await typeInto(element, 'kern.SCHED_PurgeRecords');
			expect(notesOf(element)).toEqual([LOADING_TEXT]);
		});

		it('shows the running note and the spinner during the pause for two characters or more, before the search is sent, and neither for one character', async() =>
		{
			const element = createPicker();
			const classSearch = listenForClassSearch(element);
			await typeInto(element, 'z');
			expect(notesOf(element)).toEqual([]);
			expect(spinnerOf(element)).toBeNull();

			await typeInto(element, 'zz');
			expect(classSearch).not.toHaveBeenCalled();
			expect(notesOf(element)).toEqual([RUNNING_TEXT]);
			expect(spinnerOf(element)).not.toBeNull();

			element.addEventListener('classsearch', () =>
			{
				element.searchNotes = [RUNNING_TEXT];
			});
			await waitForThePause();
			expect(notesOf(element)).toEqual([RUNNING_TEXT]);
		});

		it('shows the spinner while the classes load or a name is checked, and not once the read is over', async() =>
		{
			const element = createPicker({isLoading: true, searchNotes: [LOADING_TEXT]});
			const inputBox = () => inputOf(element).parentElement.classList;
			expect(spinnerOf(element)).not.toBeNull();
			expect(inputBox()).toContain('slds-input-has-icon_group-right');
			expect(inputBox()).not.toContain('slds-input-has-icon_right');
			element.searchNotes = [];
			element.checkingMessage = CHECKING_TEXT;
			await Promise.resolve();
			expect(spinnerOf(element)).not.toBeNull();
			element.checkingMessage = '';
			await Promise.resolve();
			expect(spinnerOf(element)).toBeNull();
			expect(inputBox()).toContain('slds-input-has-icon_right');
			expect(inputBox()).not.toContain('slds-input-has-icon_group-right');
			element.checkingMessage = CHECKING_TEXT;
			element.isLoading = false;
			await Promise.resolve();
			expect(spinnerOf(element)).toBeNull();
		});

		it('hides the spinner of a search when the text drops under two characters or returns to the chosen name', async() =>
		{
			const element = createPicker({value: 'kern.SCHED_PurgeRecords'});
			element.addEventListener('classsearch', () =>
			{
				element.isLoading = true;
			});
			await typeInto(element, 'zz');
			await waitForThePause();
			expect(spinnerOf(element)).not.toBeNull();

			await typeInto(element, 'z');
			expect(spinnerOf(element)).toBeNull();

			await typeInto(element, 'zz');
			await waitForThePause();
			expect(spinnerOf(element)).not.toBeNull();

			await typeInto(element, 'kern.SCHED_PurgeRecords');
			expect(spinnerOf(element)).toBeNull();
		});

		it('draws a line between the suggestions and the notes when both show, and none over notes alone', async() =>
		{
			const element = createPicker({searchNotes: [MORE_MATCHES_TEXT]});
			inputOf(element).click();
			await Promise.resolve();
			expect(notesBlockOf(element).classList).toContain('slds-border_top');

			await typeInto(element, 'zzz');
			element.searchNotes = [MORE_MATCHES_TEXT];
			await waitForThePause();
			expect(notesOf(element)).toEqual([MORE_MATCHES_TEXT]);
			expect(notesBlockOf(element).classList).not.toContain('slds-border_top');
		});

		it('shows the checking line under the field without the error class and without aria-invalid', () =>
		{
			const element = createPicker({checkingMessage: CHECKING_TEXT});
			expect(element.shadowRoot.querySelector('[data-testid="class-name-checking"]').textContent).toBe(CHECKING_TEXT);
			expect(errorLineOf(element).textContent).toBe('');
			expect(element.shadowRoot.querySelector('.slds-form-element').classList).not.toContain('slds-has-error');
			expect(inputOf(element).getAttribute('aria-invalid')).toBe('false');
		});

		it('hides a shown refusal while the text differs from the chosen name, and shows it again when that name is typed back and the field is left', async() =>
		{
			const element = createPicker({value: 'SCHED_NoSuchClass', errorMessage: REFUSAL});
			await typeInto(element, 'SCHED_NoSuch');
			expect(errorLineOf(element).textContent).toBe('');
			expect(element.shadowRoot.querySelector('.slds-form-element').classList).not.toContain('slds-has-error');
			expect(inputOf(element).getAttribute('aria-invalid')).toBe('false');

			await typeInto(element, 'SCHED_NoSuchClass');
			await leave(element);
			expect(errorLineOf(element).textContent).toBe(REFUSAL);
			expect(element.shadowRoot.querySelector('.slds-form-element').classList).toContain('slds-has-error');
			expect(inputOf(element).getAttribute('aria-invalid')).toBe('true');
		});
	});
});
