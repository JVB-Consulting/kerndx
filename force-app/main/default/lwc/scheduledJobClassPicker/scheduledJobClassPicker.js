// SPDX-License-Identifier: Apache-2.0
/**
 * @description The Class Name field of the scheduled job editors. It suggests the classes the editor hands it as you
 *              type, and it also takes a name the list does not show. After a short pause that follows the last key,
 *              when the text has two characters or more, it emits classsearch with the text, so the editor can look for
 *              more classes and add the ones that can be scheduled. On Enter, on Tab, on picking a suggestion, or when
 *              focus leaves the field, it emits classchange with the name, trimmed, and spelt as the list spells it
 *              when the list holds it in another letter case or with a namespace prefix. The editor checks the name and
 *              passes any problem back as errorMessage, which shows under the field.
 *
 * @author Jason van Beukering
 *
 * @date October 2026, November 2026
 */
import {api, LightningElement} from 'lwc';
import SEARCH_RUNNING_NOTE from '@salesforce/label/c.ScheduledJob_ClassSearchRunningNote';
import LIST_LOADING_NOTE from '@salesforce/label/c.ScheduledJob_ClassListLoadingNote';
import NOTHING_TO_SUGGEST_NOTE from '@salesforce/label/c.ScheduledJob_ClassSearchNothingToSuggestNote';

/**
 * @description Id of the suggestion list; ids and the attributes naming them resolve inside this component.
 *
 * @type {string}
 */
const LISTBOX_ID = 'class-picker-listbox';

/**
 * @description What separates a namespace prefix from a class name.
 *
 * @type {string}
 */
const NAMESPACE_SEPARATOR = '.';

/**
 * @description The fewest characters the trimmed text needs before the field asks for a search.
 *
 * @type {number}
 */
const MINIMUM_SEARCH_TERM_LENGTH = 2;

/**
 * @description How long the field waits after the last key before it asks for a search, in milliseconds.
 *
 * @type {number}
 */
const SEARCH_PAUSE_MILLISECONDS = 300;

/**
 * @description The field's classes while the name is fine.
 *
 * @type {string}
 */
const FORM_ELEMENT_CLASS = 'slds-form-element';

/**
 * @description The field's classes while it shows an error.
 *
 * @type {string}
 */
const FORM_ELEMENT_WITH_ERROR_CLASS = 'slds-form-element slds-has-error';

/**
 * @description The classes of the line under the field while it shows an error or nothing.
 *
 * @type {string}
 */
const FIELD_MESSAGE_CLASS = 'slds-form-element__help';

/**
 * @description The classes of the line under the field while it says a name is being checked: muted, not an error.
 *
 * @type {string}
 */
const CHECKING_FIELD_MESSAGE_CLASS = 'slds-form-element__help slds-text-color_weak';

/**
 * @description The classes of a note under the suggestions: small, muted text.
 *
 * @type {string}
 */
const NOTE_CLASS = 'slds-text-body_small slds-text-color_weak slds-var-p-horizontal_small slds-var-p-vertical_x-small';

/**
 * @description The classes of the notes while suggestions show above them: a line that parts the notes from the
 *              suggestions.
 *
 * @type {string}
 */
const NOTES_UNDER_SUGGESTIONS_CLASS = 'slds-border_top';

/**
 * @description The classes of the box around the input while it shows the search icon.
 *
 * @type {string}
 */
const INPUT_BOX_CLASS = 'slds-combobox__form-element slds-input-has-icon slds-input-has-icon_right';

/**
 * @description The classes of the box around the input while it shows the spinner: the icon group places the spinner
 *              inside the input, at its right edge.
 *
 * @type {string}
 */
const INPUT_BOX_WITH_SPINNER_CLASS = 'slds-combobox__form-element slds-input-has-icon slds-input-has-icon_group-right';

/**
 * @description The combobox's classes while the suggestions are closed.
 *
 * @type {string}
 */
const COMBOBOX_CLASS = 'slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click';

/**
 * @description The combobox's classes while the suggestions are open.
 *
 * @type {string}
 */
const OPEN_COMBOBOX_CLASS = 'slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click slds-is-open';

/**
 * @description A suggestion's classes.
 *
 * @type {string}
 */
const SUGGESTION_CLASS = 'slds-media slds-listbox__option slds-listbox__option_plain slds-media_small';

/**
 * @description The highlighted suggestion's classes.
 *
 * @type {string}
 */
const ACTIVE_SUGGESTION_CLASS = 'slds-media slds-listbox__option slds-listbox__option_plain slds-media_small slds-has-focus';

/**
 * @description What each key the field handles does, keyed by KeyboardEvent.key. Each of them stops the key's own
 *              action. Tab is not here: it commits too, but it must still move the focus, so it is handled apart.
 *
 * @type {Map<string, Function>}
 */
const KEY_HANDLERS = new Map([
	[
		'ArrowDown',
		(picker) => picker.moveActiveSuggestion(1)
	],
	[
		'ArrowUp',
		(picker) => picker.moveActiveSuggestion(-1)
	],
	[
		'Enter',
		(picker) => picker.commitActiveOrTypedName()
	],
	[
		'Escape',
		(picker) => picker.closeSuggestions()
	]
]);

/**
 * @description The key that moves the focus to the next field.
 *
 * @type {string}
 */
const TAB_KEY = 'Tab';

/**
 * @description The name to send for what was typed: the listed name equal to it in any letter case; for a name without
 *              a namespace prefix, the one listed name that is that name with a prefix; otherwise the typed text,
 *              trimmed.
 *
 * @param {string} typedName The text as typed.
 * @param {string[]} listedNames The names the list offers.
 *
 * @return {string} The name to send.
 */
export function findListedClassName(typedName, listedNames)
{
	const name = String(typedName ?? '').trim();
	const lowerCaseName = name.toLowerCase();
	const sameName = listedNames.find((listed) => listed.toLowerCase() === lowerCaseName);

	if(sameName)
	{
		return sameName;
	}

	if(name === '' || name.includes(NAMESPACE_SEPARATOR))
	{
		return name;
	}

	const prefixedNames = listedNames.filter((listed) => listed.toLowerCase().endsWith(NAMESPACE_SEPARATOR + lowerCaseName));
	return prefixedNames.length === 1 ? prefixedNames[0] : name;
}

/**
 * @description Orders two class names by name, without regard to letter case. The editor orders the names a search
 *              adds the same way.
 *
 * @param {string} left One name.
 * @param {string} right The other name.
 *
 * @return {number} Below zero when left comes first, above zero when right comes first, zero when they are equal.
 */
export function compareClassNames(left, right)
{
	const lowerCaseLeft = left.toLowerCase();
	const lowerCaseRight = right.toLowerCase();
	return Number(lowerCaseLeft > lowerCaseRight) - Number(lowerCaseLeft < lowerCaseRight);
}

export default class ScheduledJobClassPicker extends LightningElement
{
	/**
	 * @description The field's label.
	 *
	 * @type {string}
	 */
	@api label = '';

	/**
	 * @description The hint shown while the field is empty.
	 *
	 * @type {string}
	 */
	@api placeholder = '';

	/**
	 * @description Whether the field is marked as required.
	 *
	 * @type {boolean}
	 */
	@api required = false;

	/**
	 * @description Why the name cannot be used, shown under the field; empty while the name is fine. While the text
	 *              differs from the name it is about, the field does not show it.
	 *
	 * @type {string}
	 */
	@api errorMessage = '';

	/**
	 * @description The notes shown under the suggestions, one under the other, such as that more classes are being
	 *              looked for. Empty for none.
	 *
	 * @type {string[]}
	 */
	@api searchNotes = [];

	/**
	 * @description The muted line shown under the field while the name is being checked, in place of an error. Empty
	 *              for none.
	 *
	 * @type {string}
	 */
	@api checkingMessage = '';

	/**
	 * @description Whether a read for the field is out, which shows a small spinner inside the field.
	 *
	 * @type {boolean}
	 */
	@api isLoading = false;

	/**
	 * @description The text in the field as typed.
	 *
	 * @type {string}
	 */
	typedName = '';

	/**
	 * @description Whether the suggestion list is open.
	 *
	 * @type {boolean}
	 */
	isOpen = false;

	/**
	 * @description The name of the highlighted suggestion, or null when none is highlighted. It is kept by name, so a
	 *              name that arrives above it does not change which class Enter or Tab takes.
	 *
	 * @type {?string}
	 */
	activeName = null;

	/**
	 * @description The class names the list offers, taken from the options.
	 *
	 * @type {string[]}
	 */
	listedNames = [];

	/**
	 * @description The class name last taken, by setting the value or by committing a name.
	 *
	 * @type {string}
	 */
	committedName = '';

	/**
	 * @description Whether the field may ask for a search; see isSearchAvailable.
	 *
	 * @type {boolean}
	 */
	isSearchEnabled = true;

	/**
	 * @description The timer of the pause before a search is asked for, or null while no search waits.
	 *
	 * @type {?number}
	 */
	searchTimer = null;

	/**
	 * @description Whether the notes handed in are shown. A key hides them, except the loading note, because they
	 *              belong to the text before it; asking for a search shows them again.
	 *
	 * @type {boolean}
	 */
	isShowingSearchNotes = true;

	/**
	 * @description Whether a key has hidden the refusal of the chosen name. The name is then checked again when it is
	 *              taken, even if it is the same name, so a class fixed in the meantime is found.
	 *
	 * @type {boolean}
	 */
	isRefusalCleared = false;

	/**
	 * @description Whether the highlighted suggestion has moved and must be scrolled into view once the list has
	 *              rendered again.
	 *
	 * @type {boolean}
	 */
	isActiveRowScrollWaiting = false;

	/**
	 * @description The classes to suggest, as {label, value}; the value is the class name.
	 *
	 * @type {Array<{label: string, value: string}>}
	 */
	@api get options()
	{
		return this.listedNames.map((name) => ({label: name, value: name}));
	}

	set options(value)
	{
		this.listedNames = Array.isArray(value) ? value.map((option) => String(option?.value ?? '')).filter((name) => name !== '') : [];
	}

	/**
	 * @description The class name the field holds; setting it also sets the text.
	 *
	 * @type {string}
	 */
	@api get value()
	{
		return this.committedName;
	}

	set value(value)
	{
		this.committedName = value || '';
		this.typedName = this.committedName;
	}

	/**
	 * @description Whether the field may ask for a search; true unless set to false. While it is false the field emits
	 *              no classsearch and shows no sign of a search. When it turns true while the text already asks for a
	 *              search, the pause starts then.
	 *
	 * @type {boolean}
	 */
	@api get isSearchAvailable()
	{
		return this.isSearchEnabled;
	}

	set isSearchAvailable(value)
	{
		this.isSearchEnabled = value !== false;

		if(this.isSearchEnabled)
		{
			this.scheduleSearch();
		}
		else
		{
			this.cancelSearch();
		}
	}

	/**
	 * @description The suggestions to show. While the text is empty or is the chosen name: every listed class, in name
	 *              order. Otherwise the classes whose name holds the text, in any letter case, in the order of the list,
	 *              so names found by a search come under the names already shown.
	 *
	 * @return {Array<Object>} Each suggestion's name, id, selected state and classes.
	 */
	get suggestions()
	{
		const term = this.typedName.trim().toLowerCase();
		const isShowingEveryClass = term === '' || term === this.committedName.toLowerCase();
		const names = isShowingEveryClass ? [...this.listedNames].sort(compareClassNames) : this.listedNames.filter((name) => name.toLowerCase().includes(term));

		return names.map((name) => ({
			value: name,
			id: `${LISTBOX_ID}-${name}`,
			ariaSelected: name === this.activeName ? 'true' : 'false',
			optionClass: name === this.activeName ? ACTIVE_SUGGESTION_CLASS : SUGGESTION_CLASS
		}));
	}

	/**
	 * @description The name of the highlighted suggestion while it is still among the suggestions, otherwise null.
	 *
	 * @return {?string} The highlighted class name, or null.
	 */
	get activeSuggestionName()
	{
		return this.suggestions.some((suggestion) => suggestion.value === this.activeName) ? this.activeName : null;
	}

	/**
	 * @description Whether the field waits for its pause to pass before it asks for a search.
	 *
	 * @return {boolean} True while a search waits.
	 */
	get isSearchWaiting()
	{
		return this.searchTimer !== null;
	}

	/**
	 * @description Whether the text asks for a search: trimmed, it has two characters or more and is not the chosen name.
	 *
	 * @return {boolean} True when the text asks for a search.
	 */
	get isTextForSearch()
	{
		const term = this.typedName.trim();
		return term.length >= MINIMUM_SEARCH_TERM_LENGTH && term.toLowerCase() !== this.committedName.toLowerCase();
	}

	/**
	 * @description The notes to show under the suggestions: the running note while the pause runs, and the notes
	 *              handed in that belong to the current text, each once.
	 *
	 * @return {string[]} The notes, in order.
	 */
	get shownNotes()
	{
		const handedNotes = Array.isArray(this.searchNotes) ? this.searchNotes : [];
		const notes = handedNotes.filter((note) => this.isShowingSearchNotes || note === LIST_LOADING_NOTE);

		if(this.isSearchWaiting && !notes.includes(SEARCH_RUNNING_NOTE))
		{
			notes.unshift(SEARCH_RUNNING_NOTE);
		}

		return notes;
	}

	/**
	 * @description Whether the list says there is nothing to suggest: something other than the chosen name is typed,
	 *              no suggestion matches it and no note shows.
	 *
	 * @return {boolean} True when the empty state shows.
	 */
	get isEmptyStateShown()
	{
		const term = this.typedName.trim().toLowerCase();
		return term !== '' && term !== this.committedName.toLowerCase() && this.suggestions.length === 0 && this.shownNotes.length === 0;
	}

	/**
	 * @description The classes of a note under the suggestions, and of the empty state.
	 *
	 * @return {string} The classes.
	 */
	get noteClass()
	{
		return NOTE_CLASS;
	}

	/**
	 * @description The classes of the block of notes: a line above it while suggestions show above a note.
	 *
	 * @return {string} The classes, or empty.
	 */
	get notesClass()
	{
		return this.suggestions.length > 0 && this.shownNotes.length > 0 ? NOTES_UNDER_SUGGESTIONS_CLASS : '';
	}

	/**
	 * @description The text of the empty state.
	 *
	 * @return {string} The label text.
	 */
	get nothingToSuggestNote()
	{
		return NOTHING_TO_SUGGEST_NOTE;
	}

	/**
	 * @description Whether the list shows: it is open and has a suggestion, a note or the empty state to show.
	 *
	 * @return {boolean} True when the list shows.
	 */
	get isListShown()
	{
		return this.isOpen && (this.suggestions.length > 0 || this.shownNotes.length > 0 || this.isEmptyStateShown);
	}

	/**
	 * @description Whether the spinner shows inside the field: while the field waits for its pause before a search, and
	 *              while a read for the field is out that still matters. The classes loading and a name being checked
	 *              always matter. A search matters only while the text still asks for it, so the spinner goes when the
	 *              text drops under two characters or returns to the chosen name.
	 *
	 * @return {boolean} True when the spinner shows.
	 */
	get isSpinnerShown()
	{
		const handedNotes = Array.isArray(this.searchNotes) ? this.searchNotes : [];
		const isReadForTheText = Boolean(this.checkingMessage) || handedNotes.includes(LIST_LOADING_NOTE) || (this.isShowingSearchNotes && this.isTextForSearch);
		return this.isSearchWaiting || (Boolean(this.isLoading) && isReadForTheText);
	}

	/**
	 * @description The classes of the box around the input: set for the spinner while it shows, otherwise for the
	 *              search icon.
	 *
	 * @return {string} The classes.
	 */
	get inputBoxClass()
	{
		return this.isSpinnerShown ? INPUT_BOX_WITH_SPINNER_CLASS : INPUT_BOX_CLASS;
	}

	/**
	 * @description The error to show under the field: the error handed in, while the text is the name it is about.
	 *
	 * @return {string} The error, or empty.
	 */
	get shownErrorMessage()
	{
		const isTextTheChosenName = this.typedName.trim().toLowerCase() === this.committedName.toLowerCase();
		return this.errorMessage && isTextTheChosenName && !this.checkingMessage ? this.errorMessage : '';
	}

	/**
	 * @description The classes of the line under the field: muted while it says a name is being checked.
	 *
	 * @return {string} The classes for the line.
	 */
	get fieldMessageClass()
	{
		return this.checkingMessage ? CHECKING_FIELD_MESSAGE_CLASS : FIELD_MESSAGE_CLASS;
	}

	/**
	 * @description The field's classes, marking it as in error while it shows one.
	 *
	 * @return {string} The classes for the form element.
	 */
	get formElementClass()
	{
		return this.shownErrorMessage ? FORM_ELEMENT_WITH_ERROR_CLASS : FORM_ELEMENT_CLASS;
	}

	/**
	 * @description The combobox's classes, open only while the list shows.
	 *
	 * @return {string} The classes for the combobox.
	 */
	get comboboxClass()
	{
		return this.isListShown ? OPEN_COMBOBOX_CLASS : COMBOBOX_CLASS;
	}

	/**
	 * @description Whether the suggestion list shows, as the aria-expanded attribute takes it.
	 *
	 * @return {string} 'true' or 'false'.
	 */
	get ariaExpanded()
	{
		return this.isListShown ? 'true' : 'false';
	}

	/**
	 * @description Whether the field shows an error, as the aria-invalid attribute takes it.
	 *
	 * @return {string} 'true' or 'false'.
	 */
	get ariaInvalid()
	{
		return this.shownErrorMessage ? 'true' : 'false';
	}

	/**
	 * @description Whether the field is required, as the aria-required attribute takes it.
	 *
	 * @return {string} 'true' or 'false'.
	 */
	get ariaRequired()
	{
		return this.required ? 'true' : 'false';
	}

	/**
	 * @description The id of the highlighted suggestion while the list is open; null otherwise, so the input carries no
	 *              aria-activedescendant naming nothing.
	 *
	 * @return {string|null} The highlighted suggestion's id, or null.
	 */
	get activeDescendantId()
	{
		const activeName = this.activeSuggestionName;
		return this.isOpen && activeName !== null ? `${LISTBOX_ID}-${activeName}` : null;
	}

	/**
	 * @description Stops a search that still waits for its pause when the field leaves the page.
	 */
	disconnectedCallback()
	{
		this.cancelSearch();
	}

	/**
	 * @description Scrolls the highlighted suggestion into view after the keyboard moved the highlight, so a row below
	 *              the visible part of the list can be seen before Enter or Tab takes it.
	 */
	renderedCallback()
	{
		if(this.isActiveRowScrollWaiting)
		{
			this.isActiveRowScrollWaiting = false;
			this.template.querySelector('[role="option"][aria-selected="true"]').scrollIntoView({block: 'nearest'});
		}
	}

	/**
	 * @description Opens the suggestions when the field is clicked.
	 */
	handleOpen()
	{
		this.isOpen = true;
	}

	/**
	 * @description Keeps the typed text and shows the suggestions that match it, with none highlighted. It hides the
	 *              notes of the earlier text and starts the pause before a search. When the text no longer matches the
	 *              chosen name, a refusal shown for that name is hidden, and the name is checked again when it is taken.
	 *
	 * @param {Event} event The input's input event.
	 */
	handleInput(event)
	{
		const wasRefusalShown = Boolean(this.shownErrorMessage);
		this.typedName = event.target.value;
		this.isRefusalCleared = this.isRefusalCleared || (wasRefusalShown && !this.shownErrorMessage);
		this.isOpen = true;
		this.activeName = null;
		this.isShowingSearchNotes = false;
		this.scheduleSearch();
	}

	/**
	 * @description Moves through the suggestions, commits, or closes the list; other keys are left to the input. Tab
	 *              commits like Enter but keeps its own action, so the focus still moves on; the focusout that follows
	 *              then finds the name already taken.
	 *
	 * @param {KeyboardEvent} event The input's keydown event.
	 */
	handleKeyDown(event)
	{
		if(event.key === TAB_KEY)
		{
			this.commitActiveOrTypedName();
		}
		else if(KEY_HANDLERS.has(event.key))
		{
			event.preventDefault();
			KEY_HANDLERS.get(event.key)(this);
		}
	}

	/**
	 * @description Commits a picked suggestion. Runs on mousedown, with the default prevented, so the input keeps the
	 *              focus and leaving the field does not commit the half-typed text first.
	 *
	 * @param {MouseEvent} event The suggestion's mousedown event.
	 */
	handleSuggestionMouseDown(event)
	{
		event.preventDefault();
		this.commit(event.currentTarget.dataset.value);
	}

	/**
	 * @description Keeps the focus in the input when the list itself is pressed, as when its scrollbar is dragged, so
	 *              leaving the field does not commit the half-typed text.
	 *
	 * @param {MouseEvent} event The list's mousedown event.
	 */
	handleListMouseDown(event)
	{
		event.preventDefault();
	}

	/**
	 * @description Commits the typed text when focus leaves the field, not when it moves inside it. Focus leaving for
	 *              nowhere (the page itself) has no related target, which the template cannot be asked about.
	 *
	 * @param {FocusEvent} event The field's focusout event.
	 */
	handleFocusOut(event)
	{
		if(event.relatedTarget && this.template.contains(event.relatedTarget))
		{
			return;
		}

		this.commit(this.typedName);
	}

	/**
	 * @description Highlights the next or previous suggestion, opening the list; from none it starts at the first going
	 *              down and at the last going up, and it stops at either end. A highlight that moves is scrolled into
	 *              view.
	 *
	 * @param {number} step 1 for down, -1 for up.
	 */
	moveActiveSuggestion(step)
	{
		const names = this.suggestions.map((suggestion) => suggestion.value);
		const current = names.indexOf(this.activeName);
		const startIndex = step > 0 ? 0 : names.length - 1;
		const next = current === -1 ? startIndex : current + step;
		const nextName = names[Math.min(Math.max(next, 0), names.length - 1)] ?? null;
		this.isOpen = true;
		this.isActiveRowScrollWaiting = nextName !== null && nextName !== this.activeName;
		this.activeName = nextName;
	}

	/**
	 * @description Commits the highlighted suggestion while the list is open, otherwise the typed text.
	 */
	commitActiveOrTypedName()
	{
		const activeName = this.isOpen ? this.activeSuggestionName : null;
		this.commit(activeName ?? this.typedName);
	}

	/**
	 * @description Closes the list, keeping the typed text.
	 */
	closeSuggestions()
	{
		this.isOpen = false;
		this.activeName = null;
	}

	/**
	 * @description Starts the pause before a search when the field may search and the trimmed text has two characters
	 *              or more and is not the chosen name. A pause already running starts again.
	 */
	scheduleSearch()
	{
		this.cancelSearch();
		const term = this.typedName.trim();

		if(this.isSearchEnabled && this.isTextForSearch)
		{
			// eslint-disable-next-line @lwc/lwc/no-async-operation -- the pause after the last key, before the field asks for a search
			this.searchTimer = setTimeout(() =>
			{
				this.searchTimer = null;
				this.isShowingSearchNotes = true;
				this.dispatchEvent(new CustomEvent('classsearch', {detail: {term}}));
			}, SEARCH_PAUSE_MILLISECONDS);
		}
	}

	/**
	 * @description Stops a search that still waits for its pause.
	 */
	cancelSearch()
	{
		if(this.searchTimer !== null)
		{
			clearTimeout(this.searchTimer);
			this.searchTimer = null;
		}
	}

	/**
	 * @description Takes a name: cancels a search that still waits, closes the list, shows the name to send, and emits
	 *              classchange when it differs from the current one, or when it is the refused name typed again, so the
	 *              editor checks it once more.
	 *
	 * @param {string} rawName The picked or typed name.
	 */
	commit(rawName)
	{
		const name = findListedClassName(rawName, this.listedNames);
		const isCheckAskedFor = name !== this.committedName || this.isRefusalCleared;
		this.cancelSearch();
		this.isShowingSearchNotes = false;
		this.closeSuggestions();
		this.typedName = name;

		if(isCheckAskedFor)
		{
			this.committedName = name;
			this.isRefusalCleared = false;
			this.dispatchEvent(new CustomEvent('classchange', {detail: {value: name}}));
		}
	}
}
