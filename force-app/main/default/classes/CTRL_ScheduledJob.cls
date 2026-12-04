// SPDX-License-Identifier: Apache-2.0
/**
 * @description Aura-enabled controller for the Scheduled Job editors. It gives the class field its list of
 * Schedulable classes, searches and checks a class name the user types, provides parameter definitions for scheduled
 * job classes, and saves records.
 *
 * The list the class field opens with comes from the ApexTypeImplementor table (see SEL_ApexTypeImplementor), which
 * loads no class. The names of a list you stored yourself in the org cache, under the key SchedulableClasses, are added
 * to it. Kern reads that key but never writes it.
 *
 * A class the table does not list, such as a public class of your org or a class of another package that your type
 * resolver can reach, is found by a search of class names as the user types (see SEL_ApexClass).
 *
 * Each name found is then checked on its own, through the type resolvers (see UTIL_TypeResolver), so one class that
 * does not compile cannot spoil the check of another.
 *
 * @see CTRL_ScheduledJob_TEST
 * @see DTO_ScheduledParameterDefinition
 * @see IF_Schedulable
 * @see SEL_ApexClass
 * @see SEL_ApexTypeImplementor
 * @see SEL_LogEntry
 * @see UTIL_ScheduledJobRunner
 * @see UTIL_TypeResolver
 *
 * @author Jason van Beukering
 *
 * @group Controllers
 *
 * @date March 2026, November 2026
 */
@SuppressWarnings('PMD.CognitiveComplexity,PMD.CyclomaticComplexity')
public inherited sharing class CTRL_ScheduledJob
{
	/**
	 * @description The org cache key under which you may store your own list of Schedulable class names. The class field
	 * adds those names to its list. Kern only reads this key: it never writes it.
	 */
	@TestVisible
	private static final String CACHE_KEY_SCHEDULABLE_CLASSES = 'SchedulableClasses';

	/**
	 * @description The fewest characters a search term needs, spaces at either end not counted, before the class names are
	 * searched.
	 */
	private static final Integer MINIMUM_SEARCH_TERM_LENGTH = 2;

	/**
	 * @description The most class names one search returns. The field checks each name it gets, one request per name.
	 */
	private static final Integer MAXIMUM_SEARCHED_CLASS_NAMES = 10;

	/**
	 * @description The fixed fingerprint of the error entry written when the chain of type resolvers cannot be built. The
	 * fingerprint groups the entries into one problem in the Log Console, because the reads that meet the failure run each
	 * time the editor opens and on each search.
	 */
	@TestVisible
	private static final String TYPE_RESOLVER_FAILURE_FINGERPRINT = 'scheduled-job-editor-type-resolver-failed';

	/**
	 * @description How many log entries the last-run lookup reads: only the newest one is offered.
	 */
	private static final Integer NEWEST_LOG_ENTRY_ROW_LIMIT = 1;

	/**
	 * @description The name of the execution mode value in the JSON save request, in lower case. The request is matched without regard to case.
	 */
	private static final String KEY_EXECUTION_MODE = 'executionmode';

	/**
	 * @description The name of the run priority value in the JSON save request, in lower case. The request is matched without regard to case.
	 */
	private static final String KEY_RUN_PRIORITY = 'runpriority';

	/**
	 * @description The name of the overlap policy value in the JSON save request, in lower case. The request is matched without regard to case.
	 */
	private static final String KEY_OVERLAP_POLICY = 'overlappolicy';

	/**
	 * @description Returns the list the editors' class field opens with, and whether a type resolver is registered. The
	 * class description says where the names come from.
	 *
	 * A user who may not create or edit scheduled jobs gets an empty list, and the answer says that no type resolver is
	 * registered. Nothing is read for that user, because the names are read without the user's own permissions.
	 *
	 * Empty entries in the list you stored in the org cache under the key SchedulableClasses are left out, and a value of
	 * another kind under that key is ignored. Each name is listed once, without regard to letter case: the first spelling
	 * met is kept. The list is sorted without regard to letter case.
	 *
	 * The read loads none of the listed classes and writes nothing to the org cache. To say whether a type resolver is
	 * registered, it builds the chain of type resolvers, which creates the registered resolver classes and only those.
	 * When that build fails, the answer says that no resolver is registered, and one error entry is logged.
	 *
	 * A failed query is not caught: the editor then opens the field with no names, and a name can still be typed.
	 *
	 * @return The class names and whether a type resolver is registered.
	 */
	@AuraEnabled(cacheable=true)
	public static DTO_SchedulableClassList getSchedulableClasses()
	{
		DTO_SchedulableClassList classList = new DTO_SchedulableClassList();
		classList.classNames = new List<String>();
		classList.hasCustomResolver = false;

		if(!canEditScheduledJobs())
		{
			return classList;
		}

		Map<String, String> classNamesByLowerCaseName = new Map<String, String>();
		addClassNames(classNamesByLowerCaseName, new SEL_ApexTypeImplementor().findConcreteSchedulableClassNames());
		Object storedValue = UTIL_Cache.org().get(CACHE_KEY_SCHEDULABLE_CLASSES);

		if(storedValue instanceof List<Object>)
		{
			addClassNames(classNamesByLowerCaseName, (List<Object>)storedValue);
		}

		List<String> lowerCaseNames = new List<String>(classNamesByLowerCaseName.keySet());
		lowerCaseNames.sort();

		for(String lowerCaseName : lowerCaseNames)
		{
			classList.classNames.add(classNamesByLowerCaseName.get(lowerCaseName));
		}

		classList.hasCustomResolver = hasUsableCustomResolver();
		return classList;
	}

	/**
	 * @description Adds each class name of a list that is not there yet, without regard to letter case. An entry that is
	 * not text, or is blank, is left out.
	 *
	 * A list stored in the org cache can come back as a list of objects, when the cache cannot find the type it was stored
	 * with. So the entries are read one by one.
	 *
	 * @param classNamesByLowerCaseName The names added so far, each under its name in lower case. The first spelling met is
	 * kept.
	 * @param classNames The names to add.
	 */
	private static void addClassNames(Map<String, String> classNamesByLowerCaseName, List<Object> classNames)
	{
		for(Object entry : classNames)
		{
			String className = entry instanceof String ? (String)entry : null;

			if(String.isNotBlank(className) && !classNamesByLowerCaseName.containsKey(className.toLowerCase()))
			{
				classNamesByLowerCaseName.put(className.toLowerCase(), className);
			}
		}
	}

	/**
	 * @description Searches the classes for names that contain the search term, for the class field to check and suggest as
	 * the user types. It searches the classes of your org, in your namespace or with none, and the classes of other
	 * installed packages.
	 *
	 * It leaves out the classes of this package, because the list the field opens with already holds every one of them
	 * that can be scheduled. A class in a namespace is named with the namespace, a dot and the class name.
	 *
	 * The search reads the class table. To know whether a type resolver is registered, it builds the chain of type
	 * resolvers, which creates the registered resolver classes. It loads no other class.
	 *
	 * The answer is empty when:
	 * - the running user may not create or edit scheduled jobs;
	 * - the term, without spaces at either end, has fewer than two characters, or is null;
	 * - no type resolver is registered, because the package cannot then reach a class of your org that is not global. If
	 * the chain of type resolvers cannot be built, the answer is empty too, and one error entry is logged.
	 *
	 * Otherwise the answer holds at most ten names, classes without a namespace first, and says whether more names matched.
	 *
	 * @param searchTerm The text the user typed.
	 * @param excludedClassNames The names to leave out, such as the names the field already shows (see SEL_ApexClass for
	 * how a name is compared). Null leaves nothing out.
	 *
	 * @return The names found, and whether more names matched than were returned.
	 */
	@AuraEnabled
	public static DTO_ClassNameSearchResult searchSchedulableClassNames(String searchTerm, List<String> excludedClassNames)
	{
		DTO_ClassNameSearchResult result = new DTO_ClassNameSearchResult();
		result.classNames = new List<String>();
		result.hasMoreMatches = false;
		String trimmedTerm = searchTerm?.trim();

		if(!canEditScheduledJobs() || trimmedTerm == null || trimmedTerm.length() < MINIMUM_SEARCH_TERM_LENGTH || !hasUsableCustomResolver())
		{
			return result;
		}

		Set<String> excludedNames = new Set<String>(excludedClassNames ?? new List<String>());
		List<String> foundNames = new SEL_ApexClass().findClassNamesContaining(trimmedTerm, excludedNames, MAXIMUM_SEARCHED_CLASS_NAMES + 1);

		result.hasMoreMatches = foundNames.size() > MAXIMUM_SEARCHED_CLASS_NAMES;

		for(Integer index = 0; index < Math.min(foundNames.size(), MAXIMUM_SEARCHED_CLASS_NAMES); index++)
		{
			result.classNames.add(foundNames[index]);
		}

		return result;
	}

	/**
	 * @description Checks one class name, so the editor can tell the user why a name cannot be used. The check creates no
	 * instance of the class, so an abstract class answers SCHEDULABLE; the editor refuses it when it reads its parameters.
	 *
	 * The answer, in this order:
	 * - null when the running user may not create or edit scheduled jobs, or when the name is blank;
	 * - DOES_NOT_COMPILE when finding the class throws an error, for example because the class does not compile. The answer
	 * then holds the first line of the error message;
	 * - NOT_REACHABLE when no type resolver finds the class but a class of that name exists;
	 * - NOT_FOUND when no class has that name;
	 * - NOT_SCHEDULABLE when the class does not implement Schedulable;
	 * - SCHEDULABLE otherwise.
	 *
	 * When the chain of type resolvers cannot be built, one error entry is logged and the class is looked for without the
	 * custom resolvers. A package class or a global class then still passes, and a public class of your org answers
	 * NOT_REACHABLE.
	 *
	 * @param className The class name to check, as the user typed or picked it.
	 *
	 * @return The answer, or null.
	 */
	@AuraEnabled
	public static DTO_ClassNameCheck checkSchedulableClassName(String className)
	{
		if(!canEditScheduledJobs() || String.isBlank(className))
		{
			return null;
		}

		DTO_ClassNameCheck check = new DTO_ClassNameCheck();
		Type classType;

		try
		{
			classType = hasUsableCustomResolver() ? UTIL_System.findTypeForClassName(className) : UTIL_TypeResolver.getTypeForClassName(className);
		}
		catch(Exception error)
		{
			check.outcome = ClassNameCheckOutcome.DOES_NOT_COMPILE.name();
			check.compileError = error.getMessage()?.substringBefore(UTIL_String.LF).trim();
			return check;
		}

		check.outcome = findCheckOutcome(className, classType).name();
		return check;
	}

	/**
	 * @description Works out what a check found once the class was looked for without an error.
	 *
	 * @param className The class name that was checked.
	 * @param classType The type found for the name, or null when none was found.
	 *
	 * @return NOT_REACHABLE or NOT_FOUND when no type was found, depending on whether a class of that name exists;
	 * otherwise SCHEDULABLE or NOT_SCHEDULABLE.
	 */
	private static ClassNameCheckOutcome findCheckOutcome(String className, Type classType)
	{
		if(classType == null)
		{
			return new SEL_ApexClass().findByQualifiedName(className) == null ? ClassNameCheckOutcome.NOT_FOUND : ClassNameCheckOutcome.NOT_REACHABLE;
		}

		return Schedulable.class.isAssignableFrom(classType) ? ClassNameCheckOutcome.SCHEDULABLE : ClassNameCheckOutcome.NOT_SCHEDULABLE;
	}

	/**
	 * @description Says whether the running user may create or edit scheduled job records. Only such a user gets the class
	 * list, and may search or check class names, because the names are read without the user's own permissions.
	 *
	 * @return True when the running user may create or edit ScheduledJob__c records.
	 */
	private static Boolean canEditScheduledJobs()
	{
		return UTIL_SObjectDescribe.isObjectCreateable(ScheduledJob__c.SObjectType) || UTIL_SObjectDescribe.isObjectUpdateable(ScheduledJob__c.SObjectType);
	}

	/**
	 * @description Says whether a custom type resolver is registered and the chain of resolvers can be built. When the build
	 * throws, the error is logged once with a fixed fingerprint and the answer is false, as if no resolver were registered.
	 *
	 * The log saves the entry only when it can still find its own classes: a resolver that fails in every transaction also
	 * stops the log from saving it.
	 *
	 * @return True when at least one custom type resolver is registered and could be created.
	 */
	private static Boolean hasUsableCustomResolver()
	{
		try
		{
			return UTIL_TypeResolver.hasCustomResolver();
		}
		catch(Exception error)
		{
			LOG_Builder.build().error(error).withFingerprintInternal(TYPE_RESOLVER_FAILURE_FINGERPRINT).emitAt(CTRL_ScheduledJob.class.getName() + '.hasUsableCustomResolver');
			return false;
		}
	}

	/**
	 * @description Retrieves the parameter definitions declared by a scheduled job class. Validates that the class exists
	 * and implements Schedulable. If it also implements IF_Schedulable, returns the parameter definitions; otherwise
	 * returns null so the LWC falls back to the raw attributes textarea. The editors call it as soon as a class name is
	 * picked or typed, so its refusal is how a misspelt name, or a class that cannot be scheduled, is caught before save.
	 *
	 * @param className The fully qualified Apex class name to inspect.
	 *
	 * @return List of parameter definitions, or null when the class is blank or does not implement IF_Schedulable.
	 *
	 * @throws AuraHandledException When the class cannot be resolved or is not a Schedulable.
	 */
	@AuraEnabled(cacheable=true)
	public static List<DTO_ScheduledParameterDefinition> getParameterDefinitions(String className)
	{
		if(String.isBlank(className))
		{
			return null;
		}

		try
		{
			Type classType = UTIL_System.getTypeForClassName(className, Schedulable.class);
			Object instance = classType.newInstance();

			if(instance instanceof IF_Schedulable)
			{
				return ((IF_Schedulable)instance).getParameterDefinitions();
			}

			return null;
		}
		catch(Exception error)
		{
			throw new AuraHandledException(error.getMessage());
		}
	}

	/**
	 * @description Returns the IANA timezone ID of the running user.
	 *
	 * @return The running user's TimeZoneSidKey (e.g., Africa/Johannesburg).
	 */
	@AuraEnabled(cacheable=true)
	public static String getUserTimezone()
	{
		return UserInfo.getTimeZone().getID();
	}

	/**
	 * @description Saves a ScheduledJob__c record with the provided field values. Inserts a new record
	 * when recordId is null; updates the existing record otherwise. Accepts a JSON string because LWC
	 * does not support inner class or Map deserialization for @AuraEnabled parameters.
	 *
	 * The three job runner settings (execution mode, run priority and overlap policy) follow one more rule. An update
	 * leaves a setting the request does not name as it is, so a user who cannot read a setting, and so does not send
	 * it, does not change it. A setting the request names with no value is cleared: the run priority becomes blank, and
	 * the execution mode and the overlap policy take their defaults. A new record always gets the defaults for the
	 * settings the request does not name: its own scheduled job, and overlap policy Skip.
	 *
	 * The time zone works the same way. A new record with no time zone in the request gets the time zone of the user who
	 * saves it. An update with no time zone keeps the one the record has, so an edit never moves a job to the time zone of
	 * the user who edits it.
	 *
	 * @param requestJson JSON-serialized SaveRequest containing the field values.
	 *
	 * @return The saved record ID.
	 */
	@AuraEnabled
	public static Id saveRecord(String requestJson)
	{
		SaveRequest request = (SaveRequest)JSON.deserialize(requestJson, SaveRequest.class);
		Set<String> sentKeysInLowerCase = new Set<String>();

		for(String sentKey : ((Map<String, Object>)JSON.deserializeUntyped(requestJson)).keySet())
		{
			sentKeysInLowerCase.add(sentKey.toLowerCase());
		}

		Boolean isNewRecord = request.recordId == null;
		ScheduledJob__c record = new ScheduledJob__c();

		record.ClassName__c = request.className;
		record.CronExpression__c = request.cronExpression;
		record.Description__c = request.description;
		record.Id = request.recordId;
		record.IsActive__c = request.isActive == true;
		record.Parameters__c = request.parameters?.isEmpty() == false ? new DTO_NameValues(request.parameters).serialize() : null;
		record.SchedulerName__c = request.schedulerName;
		setTimezone(record, request.timezone, isNewRecord);

		if(isNewRecord || sentKeysInLowerCase.contains(KEY_EXECUTION_MODE))
		{
			record.ExecutionMode__c = String.isBlank(request.executionMode) ? UTIL_ScheduledJobRunner.EXECUTION_MODE_OWN_SCHEDULED_JOB : request.executionMode;
		}

		if(isNewRecord || sentKeysInLowerCase.contains(KEY_RUN_PRIORITY))
		{
			record.RunPriority__c = request.runPriority;
		}

		if(isNewRecord || sentKeysInLowerCase.contains(KEY_OVERLAP_POLICY))
		{
			record.OverlapPolicy__c = String.isBlank(request.overlapPolicy) ? UTIL_ScheduledJobRunner.OVERLAP_POLICY_SKIP : request.overlapPolicy;
		}

		DML_Builder.newTransaction().systemModeInternal().doUpsert(record).execute();

		return record.Id;
	}

	/**
	 * @description Sets the time zone a saved record's schedule is read in. A time zone in the request is always saved. With
	 * none, a new record gets the time zone of the user who saves it, and an existing record keeps the one it has: the field
	 * is left unset, so the save does not change it.
	 *
	 * @param record The record about to be saved.
	 * @param timezone The time zone the request sends, or blank.
	 * @param isNewRecord True when the record is about to be inserted.
	 */
	private static void setTimezone(ScheduledJob__c record, String timezone, Boolean isNewRecord)
	{
		if(String.isNotBlank(timezone))
		{
			record.Timezone__c = timezone;
		}
		else if(isNewRecord)
		{
			record.Timezone__c = UserInfo.getTimeZone().getID();
		}
	}

	/**
	 * @description The next time an expression fires in a time zone, computed by the same evaluator the job runner
	 * uses, so what the editor shows is what the job runner's check will do. The answer is read from the clock of the
	 * moment it is asked for, so every request is answered afresh. Null when the expression cannot be read or never
	 * fires.
	 *
	 * @param cronExpression The expression as typed.
	 * @param timezone The time zone key; blank means UTC.
	 *
	 * @return The next fire instant, or null.
	 */
	@AuraEnabled
	public static Datetime previewNextRun(String cronExpression, String timezone)
	{
		try
		{
			return UTIL_CronExpression.nextFireTime(cronExpression, Datetime.now(), timezone);
		}
		catch(Exception unreadable)
		{
			return null;
		}
	}

	/**
	 * @description Runs a job on the runner now, as the user who asks (see UTIL_ScheduledJobRunner.runNow). A refusal
	 * reaches the client with its label text; a lock wait or a failed write reaches it with the platform's own words,
	 * never as a generic error.
	 *
	 * @param recordId The scheduled job to run now.
	 *
	 * @return The run's platform job id.
	 */
	@AuraEnabled
	public static Id runNow(Id recordId)
	{
		try
		{
			return UTIL_ScheduledJobRunner.runNow(recordId);
		}
		catch(Exception failure)
		{
			AuraHandledException error = new AuraHandledException(failure.getMessage());
			error.setMessage(failure.getMessage());
			throw error;
		}
	}

	/**
	 * @description Whether a job runner is active, how often it checks for due jobs, and whether the running user may
	 * put a job on it: what the editor needs to offer the runner option and its presets.
	 *
	 * @return Whether a runner is active, how often it checks, and whether the running user may manage it.
	 */
	@AuraEnabled
	public static DTO_JobRunnerState getJobRunnerState()
	{
		CTRL_HealthCheck.DTO_JobRunnerStatus status = CTRL_HealthCheck.getJobRunnerStatus();
		DTO_JobRunnerState state = new DTO_JobRunnerState();
		state.isActive = status.isActive;
		state.checkIntervalMinutes = status.checkIntervalMinutes;
		state.canManage = status.canManage;
		return state;
	}

	/**
	 * @description The log entry the record's last run wrote, so the detail view can offer a way to it. A run that
	 * fails and a run that is parked both write an entry carrying the record's id, and the newest of those is the one
	 * the view opens. Null when the running user may not read log entries, or when no entry is left for the record.
	 *
	 * @param recordId The scheduled job whose last run wrote the entry.
	 *
	 * @return The entry's id, or null.
	 */
	@AuraEnabled
	public static Id findLastRunLogEntryId(Id recordId)
	{
		if(!UTIL_SObjectDescribe.isObjectAccessible(LogEntry__c.SObjectType))
		{
			return null;
		}

		List<LogEntry__c> entries = new SEL_LogEntry().findNewestByCorrelationIdOrRecordId(null, recordId, NEWEST_LOG_ENTRY_ROW_LIMIT);

		return entries.isEmpty() ? null : entries[0].Id;
	}

	/**
	 * @description The job runner as the editor sees it.
	 */
	public class DTO_JobRunnerState
	{
		/**
		 * @description True when at least one of the job runner's records still owns a scheduled job that will fire. Copied
		 * from the job runner status the Health Check reads.
		 */
		@AuraEnabled
		public Boolean isActive;

		/**
		 * @description How often the job runner checks for due jobs, in minutes, while one is active; null
		 * otherwise.
		 */
		@AuraEnabled
		public Integer checkIntervalMinutes;

		/**
		 * @description Whether the running user holds Manage Job Runner.
		 */
		@AuraEnabled
		public Boolean canManage;
	}

	/**
	 * @description The list the class field opens with, and whether the field may search for more classes.
	 */
	public class DTO_SchedulableClassList
	{
		/**
		 * @description The Schedulable class names, each once, sorted without regard to letter case. The list is empty for a
		 * user who may not create or edit scheduled jobs.
		 */
		@AuraEnabled
		public List<String> classNames;

		/**
		 * @description True when a custom type resolver is registered, so a search can find classes of your org that are not
		 * global. False when none is registered, when the chain of type resolvers cannot be built, or when the user may not
		 * create or edit scheduled jobs.
		 */
		@AuraEnabled
		public Boolean hasCustomResolver;
	}

	/**
	 * @description What a search of class names found.
	 */
	public class DTO_ClassNameSearchResult
	{
		/**
		 * @description The class names found, at most ten, classes without a namespace first. Empty when nothing was searched or nothing matched.
		 */
		@AuraEnabled
		public List<String> classNames;

		/**
		 * @description True when more names matched than were returned, so the user can type more letters to narrow the
		 * search.
		 */
		@AuraEnabled
		public Boolean hasMoreMatches;
	}

	/**
	 * @description The answer of a check of one class name.
	 */
	public class DTO_ClassNameCheck
	{
		/**
		 * @description The name of a ClassNameCheckOutcome value: what the check found.
		 */
		@AuraEnabled
		public String outcome;

		/**
		 * @description The first line of the error met while the class was looked for, when the outcome is DOES_NOT_COMPILE.
		 * Null otherwise.
		 */
		@AuraEnabled
		public String compileError;
	}

	/**
	 * @description What a check of one class name found.
	 */
	public enum ClassNameCheckOutcome
	{
		/**
		 * @description The class was found and implements Schedulable. It may still be abstract.
		 */
		SCHEDULABLE,
		/**
		 * @description No class has that name.
		 */
		NOT_FOUND,
		/**
		 * @description A class of that name exists, but the package cannot reach it: it is not global and no type resolver
		 * finds it.
		 */
		NOT_REACHABLE,
		/**
		 * @description Looking for the class threw an error, usually because the class does not compile.
		 */
		DOES_NOT_COMPILE,
		/**
		 * @description The class was found but does not implement Schedulable.
		 */
		NOT_SCHEDULABLE
	}

	/**
	 * @description Request DTO for saving a ScheduledJob__c record.
	 */
	public class SaveRequest
	{
		/**
		 * @description The existing record ID, or null for new records.
		 */
		@AuraEnabled
		public Id recordId;

		/**
		 * @description The user-friendly job name.
		 */
		@AuraEnabled
		public String schedulerName;

		/**
		 * @description The Apex class name implementing Schedulable.
		 */
		@AuraEnabled
		public String className;

		/**
		 * @description The cron expression defining the schedule.
		 */
		@AuraEnabled
		public String cronExpression;

		/**
		 * @description Whether the job should be active.
		 */
		@AuraEnabled
		public Boolean isActive;

		/**
		 * @description Optional description of the job.
		 */
		@AuraEnabled
		public String description;

		/**
		 * @description Structured map of parameter name-value pairs.
		 */
		@AuraEnabled
		public Map<String, String> parameters;

		/**
		 * @description IANA time zone ID the cron expression is read in. Blank on a new record means the saving user's time
		 * zone; blank on an existing record keeps the time zone it has.
		 */
		@AuraEnabled
		public String timezone;

		/**
		 * @description Where the job runs: OwnScheduledJob or JobRunner. Blank saves as its own scheduled job.
		 */
		@AuraEnabled
		public String executionMode;

		/**
		 * @description Order among jobs due at the same check of the job runner: lower numbers start first, blank
		 * goes last.
		 */
		@AuraEnabled
		public Decimal runPriority;

		/**
		 * @description Skip or Allow, for a job on the runner. Blank saves as Skip.
		 */
		@AuraEnabled
		public String overlapPolicy;
	}
}