// SPDX-License-Identifier: Apache-2.0
/**
 * @description The form the two ScheduledJob__c editors share: the record-page editor and the modal that Health
 *              Check opens. The two editors build on different base classes (ComponentBuilder and LightningModal),
 *              so the shared form is a class factory: give it the base class and it returns a class that carries
 *              the form's state, labels, getters, loaders, change handlers and the save path. The editor that
 *              extends the result adds only what it alone does: where errors show, what follows a save, and in
 *              the record-page editor the job runner fields.
 *
 *              An editor keeps its own getRecord wire, because the fields it reads are its own, and hands the
 *              record to applyRecord. It supplies the two members the shared save path calls: completeSave, which
 *              runs once the record is saved, and reportSaveFailure, which shows a failed save where that editor
 *              shows errors. It may extend buildSaveRequest with fields of its own.
 *
 * @author Jason van Beukering
 *
 * @date October 2026, November 2026
 */
import {api} from 'lwc';
import {getFieldValue} from 'lightning/uiRecordApi';
import {reduceErrors} from 'c/utilitySystem';
import {formatTemplateString} from 'c/utilityString';
import {getTimezoneDisplayName, parseAttributes} from 'c/utilityScheduledJob';
import {compareClassNames} from 'c/scheduledJobClassPicker';
import getSchedulableClasses from '@salesforce/apex/CTRL_ScheduledJob.getSchedulableClasses';
import searchSchedulableClassNames from '@salesforce/apex/CTRL_ScheduledJob.searchSchedulableClassNames';
import checkSchedulableClassName from '@salesforce/apex/CTRL_ScheduledJob.checkSchedulableClassName';
import getParameterDefinitions from '@salesforce/apex/CTRL_ScheduledJob.getParameterDefinitions';
import getUserTimezone from '@salesforce/apex/CTRL_ScheduledJob.getUserTimezone';
import saveRecord from '@salesforce/apex/CTRL_ScheduledJob.saveRecord';
import SCHEDULER_NAME_FIELD from '@salesforce/schema/ScheduledJob__c.SchedulerName__c';
import CLASS_NAME_FIELD from '@salesforce/schema/ScheduledJob__c.ClassName__c';
import CRON_EXPRESSION_FIELD from '@salesforce/schema/ScheduledJob__c.CronExpression__c';
import IS_ACTIVE_FIELD from '@salesforce/schema/ScheduledJob__c.IsActive__c';
import DESCRIPTION_FIELD from '@salesforce/schema/ScheduledJob__c.Description__c';
import PARAMETERS_FIELD from '@salesforce/schema/ScheduledJob__c.Parameters__c';
import TIMEZONE_FIELD from '@salesforce/schema/ScheduledJob__c.Timezone__c';
import CREATE_TITLE from '@salesforce/label/c.ScheduledJob_NewTitle';
import EDIT_TITLE from '@salesforce/label/c.ScheduledJob_EditTitle';
import SCHEDULE from '@salesforce/label/c.ScheduledJob_Schedule';
import SCHEDULE_WITH_TIMEZONE from '@salesforce/label/c.ScheduledJob_ScheduleWithTimezone';
import CLASS_NAME_NOT_SCHEDULABLE from '@salesforce/label/c.ScheduledJob_ClassNameNotSchedulable';
import CLASS_NAME_NOT_FOUND from '@salesforce/label/c.ScheduledJob_ClassNameNotFound';
import CLASS_NAME_NOT_REACHABLE from '@salesforce/label/c.ScheduledJob_ClassNameNotReachable';
import CLASS_NAME_DOES_NOT_COMPILE from '@salesforce/label/c.ScheduledJob_ClassNameDoesNotCompile';
import CLASS_NAME_NOT_SCHEDULABLE_OR_ABSTRACT from '@salesforce/label/c.ScheduledJob_ClassNameNotSchedulableOrAbstract';
import CLASS_SEARCH_RUNNING_NOTE from '@salesforce/label/c.ScheduledJob_ClassSearchRunningNote';
import CLASS_SEARCH_MORE_MATCHES_NOTE from '@salesforce/label/c.ScheduledJob_ClassSearchMoreMatchesNote';
import CLASS_LIST_LOADING_NOTE from '@salesforce/label/c.ScheduledJob_ClassListLoadingNote';
import CLASS_NAME_CHECKING_NOTE from '@salesforce/label/c.ScheduledJob_ClassNameCheckingNote';
import SAVE_FAILED from '@salesforce/label/c.ScheduledJob_SaveFailed';
import SCHEDULER_NAME_LABEL from '@salesforce/label/c.ScheduledJob_SchedulerName';
import CLASS_NAME_LABEL from '@salesforce/label/c.ScheduledJob_ClassName';
import CLASS_NAME_PLACEHOLDER from '@salesforce/label/c.ScheduledJob_ClassNamePlaceholder';
import ACTIVE_LABEL from '@salesforce/label/c.ScheduledJob_Active';
import INACTIVE_LABEL from '@salesforce/label/c.ScheduledJob_Inactive';
import PARAMETERS_HEADING from '@salesforce/label/c.ScheduledJob_Parameters';
import YES_LABEL from '@salesforce/label/c.ScheduledJob_Yes';
import NO_LABEL from '@salesforce/label/c.ScheduledJob_No';
import DESCRIPTION_LABEL from '@salesforce/label/c.ScheduledJob_Description';
import CANCEL_LABEL from '@salesforce/label/c.ScheduledJob_Cancel';
import SAVE_LABEL from '@salesforce/label/c.ScheduledJob_Save';

/**
 * @description The record fields every editor reads into the form. An editor that reads more adds its own.
 *
 * @type {Object[]}
 */
export const SCHEDULED_JOB_FORM_FIELDS = [
	SCHEDULER_NAME_FIELD,
	CLASS_NAME_FIELD,
	CRON_EXPRESSION_FIELD,
	IS_ACTIVE_FIELD,
	DESCRIPTION_FIELD,
	PARAMETERS_FIELD,
	TIMEZONE_FIELD
];

/**
 * @description The execution mode value that routes a job through the job runner.
 *
 * @type {string}
 */
export const EXECUTION_MODE_JOB_RUNNER_VALUE = 'JobRunner';

/**
 * @description The labels of the form fields and buttons every editor renders.
 *
 * @type {Object<string, string>}
 */
export const SCHEDULED_JOB_FORM_LABELS = {
	schedulerName: SCHEDULER_NAME_LABEL,
	className: CLASS_NAME_LABEL,
	classPlaceholder: CLASS_NAME_PLACEHOLDER,
	active: ACTIVE_LABEL,
	inactive: INACTIVE_LABEL,
	parameters: PARAMETERS_HEADING,
	yes: YES_LABEL,
	no: NO_LABEL,
	description: DESCRIPTION_LABEL,
	cancel: CANCEL_LABEL,
	save: SAVE_LABEL
};

/**
 * @description The answer of a class name check that says the class was found and implements Schedulable.
 *
 * @type {string}
 */
const SCHEDULABLE_OUTCOME = 'SCHEDULABLE';

/**
 * @description The refusal shown for each answer of a class name check, keyed by the answer. A class that was found and
 *              is Schedulable but was still refused cannot be created, for example because it is abstract. An answer
 *              not listed here, or no answer, gets the general refusal.
 *
 * @type {Map<string, string>}
 */
const CLASS_NAME_REFUSALS = new Map([
	[
		'NOT_FOUND',
		CLASS_NAME_NOT_FOUND
	],
	[
		'NOT_REACHABLE',
		CLASS_NAME_NOT_REACHABLE
	],
	[
		'DOES_NOT_COMPILE',
		CLASS_NAME_DOES_NOT_COMPILE
	],
	[
		'NOT_SCHEDULABLE',
		CLASS_NAME_NOT_SCHEDULABLE_OR_ABSTRACT
	],
	[
		SCHEDULABLE_OUTCOME,
		CLASS_NAME_NOT_SCHEDULABLE_OR_ABSTRACT
	]
]);

/**
 * @description Builds the shared scheduled job form on top of the given base class.
 *
 * @param {Function} baseComponent The class the editor would otherwise extend directly.
 *
 * @return {Function} A class extending baseComponent that carries the shared form.
 */
export const ScheduledJobEditorForm = (baseComponent) => class ScheduledJobEditorFormBase extends baseComponent
{
	/**
	 * @description The ScheduledJob__c record to edit. When omitted, the form creates a new record.
	 *
	 * @type {string}
	 */
	@api recordId;

	/**
	 * @description Names of parameters that render read-only. Used when a retention job is customised, to prefill
	 *              and lock the target object while leaving other parameters editable.
	 *
	 * @type {string[]}
	 */
	@api lockedFields = [];

	schedulerName = '';
	className = '';

	/**
	 * @description Why the class name cannot be scheduled, shown under the field; empty while the name is fine.
	 *
	 * @type {string}
	 */
	classNameError = '';

	/**
	 * @description The class the saved record names, so a class deleted since does not stop the record being saved,
	 *              for example to switch the job off. Empty for a new record.
	 *
	 * @type {string}
	 */
	recordClassName = '';

	/**
	 * @description The classes the class field offers, as {label, value}: the names the open read returned, then the
	 *              names earlier searches found whose check passed, then those of the latest search, in name order.
	 *
	 * @type {Array<{label: string, value: string}>}
	 */
	classOptions = [];

	/**
	 * @description The names the latest search found whose check passed, in name order without regard to letter case.
	 *
	 * @type {string[]}
	 */
	latestSearchClassNames = [];

	/**
	 * @description Counts the searches, so only the answers that belong to the latest search are used.
	 *
	 * @type {number}
	 */
	classSearchRequestNumber = 0;

	/**
	 * @description How many reads of the latest search are still out: the search itself and the check of each name
	 *              it returned.
	 *
	 * @type {number}
	 */
	pendingClassSearchReads = 0;

	/**
	 * @description Whether the latest search said that more classes match than it returned.
	 *
	 * @type {boolean}
	 */
	hasMoreClassMatches = false;

	/**
	 * @description Whether the classes the class field opens with are still being read.
	 *
	 * @type {boolean}
	 */
	isClassListLoading = false;

	/**
	 * @description Whether a picked or typed class name is still being checked. Save waits for the answer.
	 *
	 * @type {boolean}
	 */
	isCheckingClassName = false;

	/**
	 * @description Whether the class field may search for more classes: false until the classes it opens with have been
	 *              read; then true when a type resolver is registered, or when that read failed.
	 *
	 * @type {boolean}
	 */
	isClassSearchAvailable = false;

	/**
	 * @description The class names whose check did not say the class can be scheduled, during this open of the editor.
	 *              A search leaves them out, so they are not checked again; a name typed in full is still checked.
	 *
	 * @type {Set<string>}
	 */
	unusableClassNames = new Set();

	cronExpression = '';
	cronIsValid = true;
	description = '';
	isActive = false;
	isSaving = false;
	parameterDefinitions;
	parameterValues = {};
	userTimezone = '';

	/**
	 * @description The time zone the saved record's schedule is read in: null until the record has been read, and empty
	 *              when the record has none.
	 *
	 * @type {?string}
	 */
	recordTimezone = null;

	/**
	 * @description The class whose parameters were last read, so a record delivered again does not read them again.
	 *
	 * @type {string}
	 */
	lastLoadedClassName;

	/**
	 * @description Counts the requests for a class's parameters, so only the answer to the latest request is shown.
	 *
	 * @type {number}
	 */
	parameterRequestNumber = 0;

	/**
	 * @description Whether the form creates a new record rather than editing one.
	 *
	 * @return {boolean} True when there is no record to edit.
	 */
	get isCreateMode()
	{
		return !this.recordId;
	}

	/**
	 * @description The heading of the form: one title for a new record, another for an existing one.
	 *
	 * @return {string} The title to show.
	 */
	get formTitle()
	{
		return this.isCreateMode ? CREATE_TITLE : EDIT_TITLE;
	}

	/**
	 * @description The time zone the schedule is read in and saved with. A new job takes the time zone of the user who
	 *              saves it. A job being edited keeps its own time zone, so an edit never moves the job to another one.
	 *              A job saved without a time zone, for example by a script, takes the user's time zone on its first
	 *              edit, as a new job does.
	 *
	 * @return {string} The time zone ID, or empty while it is not known yet.
	 */
	get scheduleTimezone()
	{
		const editTimezone = this.recordTimezone === null ? '' : this.recordTimezone || this.userTimezone;
		return this.isCreateMode ? this.userTimezone : editTimezone;
	}

	/**
	 * @description The heading of the schedule section, naming the time zone the schedule is read in once it is known.
	 *
	 * @return {string} The heading to show.
	 */
	get scheduleHeading()
	{
		if(this.scheduleTimezone)
		{
			return formatTemplateString(SCHEDULE_WITH_TIMEZONE, [getTimezoneDisplayName(this.scheduleTimezone)]);
		}

		return SCHEDULE;
	}

	/**
	 * @description Whether Save is closed: while saving, while a picked or typed class name is still being checked, while
	 *              the class field holds an error about a class chosen in this edit, until the required fields are filled
	 *              and the expression is valid, and while a required parameter has been cleared.
	 *
	 * @return {boolean} True when the Save button is disabled.
	 */
	get isSaveDisabled()
	{
		const isBusyOrRefused = this.isSaving || this.isCheckingClassName || this.hasBlockingClassNameError;
		const hasRequiredFields = Boolean(this.cronIsValid && this.schedulerName && this.className && this.cronExpression);

		// A parameter input renders pre-filled with its defaultValue, so an untouched default
		// satisfies the requirement; only an explicitly cleared entry ('') leaves it unmet.
		const isRequiredParameterCleared = Boolean(this.hasParameterDefinitions && this.parameterDefinitions.some(
				(parameter) => parameter.isRequired && !(this.parameterValues[parameter.name] ?? parameter.defaultValue)));

		return isBusyOrRefused || !hasRequiredFields || isRequiredParameterCleared;
	}

	/**
	 * @description Whether the class field's error closes Save. It does for a class picked or typed in this edit, and not
	 *              for the class the saved record already names, which may have been deleted since and still needs
	 *              switching off.
	 *
	 * @return {boolean} True when Save stays closed because of the class name.
	 */
	get hasBlockingClassNameError()
	{
		return Boolean(this.classNameError) && this.className !== this.recordClassName;
	}

	/**
	 * @description The notes the class field shows under its suggestions: that the classes are loading, that more
	 *              classes are being looked for, and that more classes match than the search returned.
	 *
	 * @return {string[]} The notes, in order; empty for none.
	 */
	get classSearchNotes()
	{
		const notes = [];

		if(this.isClassListLoading)
		{
			notes.push(CLASS_LIST_LOADING_NOTE);
		}
		else
		{
			if(this.pendingClassSearchReads > 0)
			{
				notes.push(CLASS_SEARCH_RUNNING_NOTE);
			}

			if(this.hasMoreClassMatches)
			{
				notes.push(CLASS_SEARCH_MORE_MATCHES_NOTE);
			}
		}

		return notes;
	}

	/**
	 * @description The muted line under the class field while a picked or typed name is being checked.
	 *
	 * @return {string} The line, or empty.
	 */
	get classCheckingMessage()
	{
		return this.isCheckingClassName ? CLASS_NAME_CHECKING_NOTE : '';
	}

	/**
	 * @description Whether a read for the class field is out: the classes it opens with, a search or a check of the
	 *              latest search, or the check of a picked or typed name. The field then shows a spinner.
	 *
	 * @return {boolean} True while such a read is out.
	 */
	get isClassFieldLoading()
	{
		return this.isClassListLoading || this.pendingClassSearchReads > 0 || this.isCheckingClassName;
	}

	/**
	 * @description The class names a search leaves out: the names the field already holds, and the names whose check
	 *              failed during this open of the editor.
	 *
	 * @return {string[]} The names.
	 */
	get excludedClassNames()
	{
		return [
			...new Set([
				...this.classOptions.map((option) => option.value),
				...this.unusableClassNames
			])
		];
	}

	/**
	 * @description Whether the chosen class declares any parameters.
	 *
	 * @return {boolean} True when there is at least one parameter to render.
	 */
	get hasParameterDefinitions()
	{
		return Boolean(this.parameterDefinitions && this.parameterDefinitions.length > 0);
	}

	/**
	 * @description The parameter inputs to render: one per declared parameter, typed, pre-filled with the entered value
	 *              or the default, and locked when its name is in lockedFields.
	 *
	 * @return {Object[]} The inputs in declaration order.
	 */
	get editParameterFields()
	{
		if(!this.hasParameterDefinitions)
		{
			return [];
		}

		const lockedNames = Array.isArray(this.lockedFields) ? this.lockedFields : [];

		return this.parameterDefinitions.map((parameter) =>
		{
			const value = this.parameterValues[parameter.name] ?? parameter.defaultValue ?? '';
			const type = String(parameter.dataType || '').toUpperCase();

			return {
				name: parameter.name,
				label: parameter.label,
				description: parameter.description,
				isRequired: parameter.isRequired,
				dataType: parameter.dataType,
				testId: 'param-' + parameter.name,
				value,
				isText: type === 'TEXT',
				isNumeric: type === 'NUMERIC',
				isToggle: type === 'FLAG',
				isLocked: lockedNames.indexOf(parameter.name) !== -1,
				toggleChecked: type === 'FLAG' && String(value).toLowerCase() === 'true'
			};
		});
	}

	/**
	 * @description Reads the classes on offer and the user's time zone as soon as the form is on the page.
	 */
	connectedCallback()
	{
		this.loadSchedulableClasses();
		this.loadUserTimezone();
	}

	/**
	 * @description Reads the time zone the schedule is shown in. A failure leaves the heading without a zone.
	 *
	 * @return {Promise<void>} Resolves once the zone has been read.
	 */
	async loadUserTimezone()
	{
		try
		{
			this.userTimezone = await getUserTimezone({});
		}
		catch
		{
			this.userTimezone = '';
		}
	}

	/**
	 * @description Reads the classes the class field opens with, and whether a type resolver is registered, which decides
	 *              whether the field may search for more. An answer that is null or a plain list of names is read as the
	 *              names, with a search allowed. A failure leaves the list empty and allows a search; a name can still be
	 *              typed.
	 *
	 * @return {Promise<void>} Resolves once the list has been read.
	 */
	async loadSchedulableClasses()
	{
		this.isClassListLoading = true;

		try
		{
			const answer = await getSchedulableClasses({});
			const isPlainList = answer === null || answer === undefined || Array.isArray(answer);
			const classNames = (isPlainList ? answer : answer.classNames) || [];

			this.classOptions = classNames.map((name) => ({label: name, value: name}));
			this.isClassSearchAvailable = isPlainList || answer.hasCustomResolver !== false;
		}
		catch
		{
			this.classOptions = [];
			this.isClassSearchAvailable = true;
		}
		finally
		{
			this.isClassListLoading = false;
		}
	}

	/**
	 * @description Searches for more classes when the class field asks for it.
	 *
	 * @param {CustomEvent} event The class field's classsearch event, carrying the typed text.
	 *
	 * @return {Promise<void>} Resolves once the search and its checks have answered.
	 */
	handleClassSearch(event)
	{
		return this.searchClassNames(event.detail.term);
	}

	/**
	 * @description Asks the server for class names that hold the term and that the field does not already hold, then
	 *              checks each returned name in a request of its own and adds each one whose check passes. The class
	 *              field asks for a search only when it may and the term is long enough. An answer that arrives after a
	 *              newer search started is ignored. A failed search leaves the suggestions as they were.
	 *
	 * @param {string} searchTerm The typed text, without spaces at either end.
	 *
	 * @return {Promise<void>} Resolves once the search and its checks have answered.
	 */
	async searchClassNames(searchTerm)
	{
		this.classSearchRequestNumber += 1;
		const requestNumber = this.classSearchRequestNumber;
		this.pendingClassSearchReads = 1;
		this.hasMoreClassMatches = false;
		this.latestSearchClassNames = [];
		let result;

		try
		{
			result = await searchSchedulableClassNames({searchTerm, excludedClassNames: this.excludedClassNames});
		}
		catch
		{
			result = null;
		}

		if(requestNumber === this.classSearchRequestNumber)
		{
			const classNames = result?.classNames ?? [];
			this.hasMoreClassMatches = result?.hasMoreMatches === true;
			this.pendingClassSearchReads = classNames.length;
			await Promise.all(classNames.map((className) => this.checkSearchedClassName(className, requestNumber)));
		}
	}

	/**
	 * @description Checks one name a search returned and adds it to the suggestions when the check says it can be
	 *              scheduled, among the names the same search added, in name order. A name whose check says anything
	 *              else, answers nothing or fails is dropped without a word and is not checked again during this open of
	 *              the editor. An answer that belongs to an earlier search adds nothing.
	 *
	 * @param {string} className The name the search returned.
	 * @param {number} requestNumber The number of the search that returned it.
	 *
	 * @return {Promise<void>} Resolves once the check has answered.
	 */
	async checkSearchedClassName(className, requestNumber)
	{
		let check;

		try
		{
			check = await checkSchedulableClassName({className});
		}
		catch
		{
			check = null;
		}

		const isSchedulable = check?.outcome === SCHEDULABLE_OUTCOME;

		if(!isSchedulable)
		{
			this.unusableClassNames.add(className);
		}

		if(requestNumber === this.classSearchRequestNumber)
		{
			this.pendingClassSearchReads -= 1;

			if(isSchedulable && !this.classOptions.some((option) => option.value === className))
			{
				this.latestSearchClassNames = [
					...this.latestSearchClassNames,
					className
				].sort(compareClassNames);
				const latestNames = new Set(this.latestSearchClassNames);
				this.classOptions = [
					...this.classOptions.filter((option) => !latestNames.has(option.value)),
					...this.latestSearchClassNames.map((name) => ({label: name, value: name}))
				];
			}
		}
	}

	/**
	 * @description Finds out why a class name was refused, and returns the sentence the class field shows for it: that no
	 *              class has the name, that the package cannot reach the class, that it does not compile (with the first
	 *              error line), or that it cannot be scheduled. When the check fails or answers nothing, the general
	 *              refusal.
	 *
	 * @param {string} className The refused class name.
	 *
	 * @return {Promise<string>} The refusal, with the class name filled in.
	 */
	async explainClassNameRefusal(className)
	{
		let check;

		try
		{
			check = await checkSchedulableClassName({className});
		}
		catch
		{
			check = null;
		}

		if(check?.outcome !== SCHEDULABLE_OUTCOME)
		{
			this.unusableClassNames.add(className);
		}

		const refusal = CLASS_NAME_REFUSALS.get(check?.outcome) ?? CLASS_NAME_NOT_SCHEDULABLE;
		return formatTemplateString(refusal, [
			className,
			check?.compileError ?? ''
		]);
	}

	/**
	 * @description Fills the form from the record the editor's wire delivered, and reads the parameters its class
	 *              declares the first time that class is seen.
	 *
	 * @param {Object} data The record as the getRecord wire delivers it.
	 */
	applyRecord(data)
	{
		const currentClassName = getFieldValue(data, CLASS_NAME_FIELD);

		this.schedulerName = getFieldValue(data, SCHEDULER_NAME_FIELD) || '';
		this.className = currentClassName || '';
		this.recordClassName = this.className;
		this.cronExpression = getFieldValue(data, CRON_EXPRESSION_FIELD) || '';
		this.isActive = getFieldValue(data, IS_ACTIVE_FIELD) || false;
		this.description = getFieldValue(data, DESCRIPTION_FIELD) || '';
		this.parameterValues = {...parseAttributes(getFieldValue(data, PARAMETERS_FIELD) || '')};
		this.recordTimezone = getFieldValue(data, TIMEZONE_FIELD) || '';

		if(currentClassName && currentClassName !== this.lastLoadedClassName)
		{
			this.lastLoadedClassName = currentClassName;
			this.loadParameterDefinitions(currentClassName);
		}
	}

	/**
	 * @description Reads the parameters the class declares, which also checks the name: a name that cannot be found, or
	 *              that names a class that is not Schedulable, is refused, and the field says why, once a second read
	 *              has found the reason. Until the last of these reads has answered, the name counts as being checked.
	 *
	 *              When the user picks another class before the answer comes back, the older answer is ignored, so the
	 *              rows and the message always belong to the class picked last.
	 *
	 * @param {string} className The class name, picked, typed or prefilled.
	 *
	 * @return {Promise<boolean|null>} True when the class was accepted, false when the name was refused, null when a
	 *                                 later request replaced this one and its answer was ignored.
	 */
	async loadParameterDefinitions(className)
	{
		this.parameterRequestNumber += 1;
		const requestNumber = this.parameterRequestNumber;
		let definitions;
		let isAccepted;

		try
		{
			definitions = await getParameterDefinitions({className});
			isAccepted = true;
		}
		catch
		{
			definitions = null;
			isAccepted = false;
		}

		const isLatestRequest = () => requestNumber === this.parameterRequestNumber;
		let answer = null;

		if(isLatestRequest())
		{
			this.parameterDefinitions = definitions;
			const classNameError = isAccepted ? '' : await this.explainClassNameRefusal(className);

			if(isLatestRequest())
			{
				if(isAccepted)
				{
					const lowerCaseClassName = className.toLowerCase();
					this.unusableClassNames = new Set([...this.unusableClassNames].filter((name) => name.toLowerCase() !== lowerCaseClassName));
				}

				this.classNameError = classNameError;
				this.isCheckingClassName = false;
				answer = isAccepted;
			}
		}

		return answer;
	}

	/**
	 * @description Keeps the scheduler name as typed.
	 *
	 * @param {CustomEvent} event The input's change event.
	 */
	handleSchedulerNameChange(event)
	{
		this.schedulerName = event.detail.value;
	}

	/**
	 * @description Keeps the picked or typed class name and checks it by reading its parameters. A search still running
	 *              is dropped. An emptied name is not checked, so it shows no checking line.
	 *
	 * @param {CustomEvent} event The class field's classchange event.
	 */
	handleClassNameChange(event)
	{
		this.className = event.detail.value;
		this.classNameError = '';
		this.isCheckingClassName = Boolean(this.className);
		this.classSearchRequestNumber += 1;
		this.pendingClassSearchReads = 0;
		this.hasMoreClassMatches = false;
		this.loadParameterDefinitions(this.className);
	}

	/**
	 * @description Keeps whether the job is active.
	 *
	 * @param {CustomEvent} event The toggle's change event.
	 */
	handleIsActiveChange(event)
	{
		this.isActive = event.detail.checked;
	}

	/**
	 * @description Keeps the description as typed.
	 *
	 * @param {CustomEvent} event The textarea's change event.
	 */
	handleDescriptionChange(event)
	{
		this.description = event.detail.value;
	}

	/**
	 * @description Keeps the cron expression and whether the cron editor found it valid.
	 *
	 * @param {CustomEvent} event The cron editor's cronchange event.
	 */
	handleCronChange(event)
	{
		this.cronExpression = event.detail.value;
		this.cronIsValid = event.detail.isValid !== false;
	}

	/**
	 * @description Keeps a parameter's entered value, as text; a toggle keeps 'true' or 'false'.
	 *
	 * @param {CustomEvent} event The parameter input's change event.
	 */
	handleParameterChange(event)
	{
		const parameterName = event.target.dataset.parameterName;
		const value = event.target.type === 'toggle' ? String(event.detail.checked) : String(event.detail.value ?? '');
		this.parameterValues = {...this.parameterValues, [parameterName]: value};
	}

	/**
	 * @description Builds the request the controller saves: the form as displayed, with every parameter the chosen class
	 *              declares carrying its entered value or its default. This prunes entries left behind by a previously
	 *              chosen class and persists untouched defaults.
	 *
	 * @return {Object} The save request.
	 */
	buildSaveRequest()
	{
		let parameters = null;

		if(this.hasParameterDefinitions)
		{
			parameters = {};

			for(const parameter of this.parameterDefinitions)
			{
				parameters[parameter.name] = String(this.parameterValues[parameter.name] ?? parameter.defaultValue ?? '');
			}
		}

		return {
			recordId: this.recordId || null,
			schedulerName: this.schedulerName,
			className: this.className,
			cronExpression: this.cronExpression,
			isActive: this.isActive === true,
			description: this.description,
			parameters,
			timezone: this.scheduleTimezone
		};
	}

	/**
	 * @description Saves the form, then hands the saved record's id to completeSave; a failure goes to reportSaveFailure
	 *              as the message the error carries, or the save-failed label when it carries none.
	 *
	 * @return {Promise<void>} Resolves once the save has completed or failed.
	 */
	async handleSave()
	{
		try
		{
			this.isSaving = true;

			const resultId = await saveRecord({requestJson: JSON.stringify(this.buildSaveRequest())});
			await this.completeSave(resultId || this.recordId);
		}
		catch(error)
		{
			let message = SAVE_FAILED;

			try
			{
				const reduced = reduceErrors(error);
				if(reduced)
				{
					message = reduced;
				}
			}
			catch
			{
				// use default message
			}

			this.reportSaveFailure(message);
		}
		finally
		{
			this.isSaving = false;
		}
	}
};
