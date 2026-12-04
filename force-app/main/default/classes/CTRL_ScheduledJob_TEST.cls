// SPDX-License-Identifier: Apache-2.0
/**
 * @description Tests for CTRL_ScheduledJob controller methods.
 *
 * @see CTRL_ScheduledJob
 *
 * @author Jason van Beukering
 *
 * @group Controllers
 *
 * @date March 2026, December 2026
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs,PMD.CyclomaticComplexity,PMD.NcssCount')
@IsTest(seeAllData=false isParallel=false)
private class CTRL_ScheduledJob_TEST
{
	/**
	 * @description Company name identifying the administrator who holds the Kern Job Runner Management permission set.
	 */
	private static final String MANAGING_ADMIN_COMPANY = 'CTRL_ScheduledJob_TEST-managing';

	/**
	 * @description Company name identifying the user who holds no access to the log entry object.
	 */
	private static final String RESTRICTED_USER_COMPANY = 'CTRL_ScheduledJob_TEST-restricted';

	/**
	 * @description Company name identifying the user who holds no job runner permission. A package install writes the
	 * Manage Job Runner permission into the System Administrator profile. So this user is on the Standard User profile,
	 * which the default install leaves without that permission.
	 */
	private static final String EDITOR_WITHOUT_JOB_RUNNER_COMPANY = 'CTRL_ScheduledJob_TEST-editorWithoutJobRunner';

	/**
	 * @description The schedule of the jobs the job runner setting tests save: every day at noon.
	 */
	private static final String NOON_EVERY_DAY = '0 0 12 * * ?';

	/**
	 * @description The time zone the job runner record is stored with, so the test's save request can send it back unchanged.
	 */
	private static final String STORED_TIMEZONE = 'UTC';

	/**
	 * @description A time zone that is not the saving user's, for the jobs that test how an edit treats the stored time zone.
	 */
	private static final String OTHER_TIMEZONE = 'Asia/Tokyo';

	/**
	 * @description The name of the time zone value in the JSON request the editors send.
	 */
	private static final String TIMEZONE_KEY = 'timezone';

	/**
	 * @description The description a user without the job runner permission writes over the stored one.
	 */
	private static final String EDITED_DESCRIPTION = 'Description edited by a user without the job runner permission';

	/**
	 * @description The name of the run priority value in the JSON request the editors send.
	 */
	private static final String RUN_PRIORITY_KEY = 'runPriority';

	/**
	 * @description The run priority stored on the job runner record before the tests save it.
	 */
	private static final Decimal STORED_RUN_PRIORITY = 5;

	/**
	 * @description The name of the run priority value written with a capital first letter, as a caller may send it.
	 */
	private static final String RUN_PRIORITY_KEY_WITH_CAPITAL_LETTER = 'RunPriority';

	/**
	 * @description The run priority the tests save over the stored one.
	 */
	private static final Decimal CHANGED_RUN_PRIORITY = 7;

	/**
	 * @description A class name a subscriber stores by hand under the org cache key of the class list.
	 */
	private static final String CACHED_CLASS_NAME = 'CachedSchedulable';

	/**
	 * @description The first in sorted order of the two class names the mocked query of Schedulable classes returns. It
	 * starts with a small letter, so a sort that puts capital letters first would move it to the end.
	 */
	private static final String FIRST_QUERIED_CLASS_NAME = 'betaJob';

	/**
	 * @description The second in sorted order of the two class names the mocked query of Schedulable classes returns.
	 */
	private static final String SECOND_QUERIED_CLASS_NAME = 'DeltaJob';

	/**
	 * @description A class name that starts with a small letter, for the test of the sort order.
	 */
	private static final String SMALL_LETTER_CLASS_NAME = 'accountJob';

	/**
	 * @description A class name that is the same as SMALL_LETTER_CLASS_NAME with a capital letter and a number added, for the
	 * test of the sort order.
	 */
	private static final String CAPITAL_LETTER_CLASS_NAME = 'AccountJob2';

	/**
	 * @description A class name that comes last in name order, for the test of the sort order.
	 */
	private static final String LAST_CLASS_NAME = 'ZzJob';

	/**
	 * @description The namespace of another installed package, for a class name with a namespace in front.
	 */
	private static final String OTHER_PACKAGE_NAMESPACE = 'acme';

	/**
	 * @description The name of a class of another installed package, without its namespace.
	 */
	private static final String OTHER_PACKAGE_CLASS_NAME = 'SCHED_Archive';

	/**
	 * @description A search term of one character, shorter than the two characters a search needs.
	 */
	private static final String ONE_CHARACTER_TERM = 'S';

	/**
	 * @description A search term of one character with a space on each side. Without the spaces it is too short.
	 */
	private static final String ONE_CHARACTER_TERM_WITH_SPACES = ' S ';

	/**
	 * @description A blank search term.
	 */
	private static final String BLANK_TERM = ' ';

	/**
	 * @description How many names a search returns at most.
	 */
	private static final Integer MAXIMUM_SEARCHED_CLASS_NAMES = 10;

	/**
	 * @description A number of matching class names smaller than the most a search returns.
	 */
	private static final Integer FEWER_MATCHES_THAN_THE_MAXIMUM = 3;

	/**
	 * @description The first line of the error message a test resolver throws for a class that does not compile.
	 */
	private static final String COMPILE_ERROR_FIRST_LINE = 'Dependent class is invalid and needs recompilation';

	/**
	 * @description The second line of the error message a test resolver throws for a class that does not compile.
	 */
	private static final String COMPILE_ERROR_SECOND_LINE = 'Class.ZzBrokenJob: line 4, column 9';

	/**
	 * @description The message of the error thrown when the test resolver that cannot be created is created.
	 */
	private static final String RESOLVER_CREATION_ERROR = 'This test resolver cannot be created';

	/**
	 * @description How many instances of CountedSchedulable were created in the test. The counter is kept on the outer class,
	 * because an inner class cannot hold a static field.
	 */
	private static Integer countedSchedulableInstances = 0;

	/**
	 * @description The user for whom UnbuildableResolver cannot be created. Kept on the outer class, because an inner class
	 * cannot hold a static field.
	 */
	private static Id resolverRefusingUserId;

	/**
	 * @description Inserts the administrator who holds the Kern Job Runner Management permission set, read back by
	 * getManagingAdmin, the user without access to the log entry object, read back by getRestrictedUser, and the
	 * Standard User who may edit Scheduled Jobs but holds no job runner permission, read back by
	 * getEditorWithoutJobRunnerPermission.
	 */
	@TestSetup
	private static void setupUsers()
	{
		TST_Factory.newUserWithPermissionSet(SEL_Profile.PROFILE_SYSTEM_ADMIN, MANAGING_ADMIN_COMPANY, UTIL_ScheduledJobRunner.JOB_RUNNER_MANAGEMENT_PERMISSION_SET_NAME);
		TST_Factory.insertUser(SEL_Profile.PROFILE_MINIMUM_ACCESS, RESTRICTED_USER_COMPANY);
		TST_Factory.newUserWithPermissionSet(SEL_Profile.PROFILE_STANDARD_USER, EDITOR_WITHOUT_JOB_RUNNER_COMPANY, SEL_PermissionSet.ADMIN_PERMISSION_SET_API_NAME);
	}

	/**
	 * @description Reads back the administrator who holds the Kern Job Runner Management permission set.
	 *
	 * @return The managing administrator.
	 */
	private static User getManagingAdmin()
	{
		return new SEL_User().findByCompanyName(MANAGING_ADMIN_COMPANY);
	}

	/**
	 * @description Reads back the user who may not read log entries.
	 *
	 * @return The restricted user.
	 */
	private static User getRestrictedUser()
	{
		return new SEL_User().findByCompanyName(RESTRICTED_USER_COMPANY);
	}

	/**
	 * @description Reads back the Standard User who may create and edit Scheduled Jobs through the Administrator
	 * permission set, but holds no job runner permission.
	 *
	 * @return The user who may edit Scheduled Jobs but not put a job on the job runner.
	 */
	private static User getEditorWithoutJobRunnerPermission()
	{
		return new SEL_User().findByCompanyName(EDITOR_WITHOUT_JOB_RUNNER_COMPANY);
	}

	/**
	 * @description Plain Schedulable class without IF_Schedulable for testing.
	 */
	@SuppressWarnings('PMD.EmptyStatementBlock,PMD.KernUseSchedulerBase')
	public class PlainSchedulable implements Schedulable
	{
		/**
		 * @description No-op execute.
		 *
		 * @param context The SchedulableContext.
		 */
		public void execute(SchedulableContext context)
		{
		}
	}

	/**
	 * @description Tests that getSchedulableClasses returns known Schedulable class names from the real query.
	 */
	@IsTest
	private static void shouldReturnSchedulableClasses()
	{
		System.runAs(getManagingAdmin())
		{
			List<String> classNames = CTRL_ScheduledJob.getSchedulableClasses().classNames;

			Assert.isFalse(classNames.isEmpty(), 'Expected at least one Schedulable class');
			Assert.isTrue(classNames.contains(SCHED_DeactivateUsers.class.getName()), 'Expected the list to hold SCHED_DeactivateUsers, but it is ' + classNames);
		}
	}

	/**
	 * @description Tests that a user who may not create or edit scheduled jobs gets an empty list, and is told that no type
	 * resolver is registered. Names are staged in the query and in the org cache, and a type resolver is in place, so only
	 * the access check can make the answer empty.
	 */
	@IsTest
	private static void shouldReturnNoClassesToAUserWhoMayNotEditScheduledJobs()
	{
		putResolverInPlace();
		registerSchedulableClassRows(new List<String> {FIRST_QUERIED_CLASS_NAME, SECOND_QUERIED_CLASS_NAME});
		UTIL_Cache.org().put(CTRL_ScheduledJob.CACHE_KEY_SCHEDULABLE_CLASSES, new List<String> {CACHED_CLASS_NAME});

		System.runAs(getRestrictedUser())
		{
			CTRL_ScheduledJob.DTO_SchedulableClassList classList = CTRL_ScheduledJob.getSchedulableClasses();

			Assert.isTrue(classList.classNames.isEmpty(), 'Expected no names for a user who may not edit scheduled jobs, but the list is ' + classList.classNames);
			Assert.isFalse(classList.hasCustomResolver, 'Expected no type resolver to be reported to a user who may not edit scheduled jobs');
		}
	}

	/**
	 * @description Tests that a user who is not an administrator gets the list when a permission set lets them create and
	 * edit scheduled jobs. The user is on the Standard User profile and holds the Administrator permission set of the
	 * package.
	 */
	@IsTest
	private static void shouldReturnTheClassesToAStandardUserWhoMayEditScheduledJobs()
	{
		registerSchedulableClassRows(new List<String> {FIRST_QUERIED_CLASS_NAME, SECOND_QUERIED_CLASS_NAME});

		System.runAs(getEditorWithoutJobRunnerPermission())
		{
			List<String> classNames = CTRL_ScheduledJob.getSchedulableClasses().classNames;

			Assert.areEqual(new List<String> {FIRST_QUERIED_CLASS_NAME, SECOND_QUERIED_CLASS_NAME}, classNames, 'Expected the names of the query');
		}
	}

	/**
	 * @description Tests that the names of a list a subscriber stored by hand in the org cache are added to the names of
	 * the query, and the whole list is sorted without regard to letter case. In an org with no org cache room nothing can
	 * be stored, so the list holds the names of the query alone.
	 */
	@IsTest
	private static void shouldAddTheNamesOfAListStoredByHand()
	{
		registerSchedulableClassRows(new List<String> {SECOND_QUERIED_CLASS_NAME, FIRST_QUERIED_CLASS_NAME});
		UTIL_Cache.org().put(CTRL_ScheduledJob.CACHE_KEY_SCHEDULABLE_CLASSES, new List<String> {CACHED_CLASS_NAME});

		System.runAs(getManagingAdmin())
		{
			List<String> classNames = CTRL_ScheduledJob.getSchedulableClasses().classNames;

			Assert.areEqual(getExpectedNamesWithTheStoredName(), classNames, 'Expected the names of the query and of the stored list, sorted');
		}
	}

	/**
	 * @description Tests that a name both in the query and in the list stored by hand is listed once. In an org with no
	 * org cache room nothing can be stored, so the list holds the names of the query alone.
	 */
	@IsTest
	private static void shouldListEachNameOnceWhenTheStoredListRepeatsAQueryName()
	{
		registerSchedulableClassRows(new List<String> {FIRST_QUERIED_CLASS_NAME, SECOND_QUERIED_CLASS_NAME});
		UTIL_Cache.org().put(CTRL_ScheduledJob.CACHE_KEY_SCHEDULABLE_CLASSES, new List<String> {FIRST_QUERIED_CLASS_NAME, CACHED_CLASS_NAME});

		System.runAs(getManagingAdmin())
		{
			List<String> classNames = CTRL_ScheduledJob.getSchedulableClasses().classNames;

			Assert.areEqual(getExpectedNamesWithTheStoredName(), classNames, 'Expected each name once, sorted');
		}
	}

	/**
	 * @description Tests that empty entries of a stored list are left out, and that a name is listed once when another
	 * entry spells it with other capital letters. The first spelling met is kept: the query's spelling, then the first
	 * spelling in the stored list.
	 *
	 * In an org with no org cache room nothing can be stored, so the list holds the names of the query alone.
	 */
	@IsTest
	private static void shouldLeaveOutEmptyEntriesAndNamesThatDifferOnlyInLetterCase()
	{
		registerSchedulableClassRows(new List<String> {FIRST_QUERIED_CLASS_NAME, SECOND_QUERIED_CLASS_NAME});
		List<String> storedNames = new List<String> {FIRST_QUERIED_CLASS_NAME.toUpperCase(), null, BLANK_TERM, UTIL_String.EMPTY};
		storedNames.addAll(new List<String> {CACHED_CLASS_NAME, CACHED_CLASS_NAME.toLowerCase()});
		UTIL_Cache.org().put(CTRL_ScheduledJob.CACHE_KEY_SCHEDULABLE_CLASSES, storedNames);

		System.runAs(getManagingAdmin())
		{
			List<String> classNames = CTRL_ScheduledJob.getSchedulableClasses().classNames;

			Assert.areEqual(getExpectedNamesWithTheStoredName(), classNames, 'Expected each name once in its first spelling, and no empty entry');
		}
	}

	/**
	 * @description Tests that a stored list is still read when the org cache gives it back as a list of objects. The cache
	 * does that when it cannot find the type the list was stored with, which happens when the chain of type resolvers
	 * cannot be built.
	 *
	 * In an org with no org cache room nothing can be stored, so the list holds the names of the query alone.
	 */
	@IsTest
	private static void shouldAddTheNamesOfAStoredListThatComesBackWithoutItsType()
	{
		User managingAdmin = getManagingAdmin();
		registerResolverThatCannotBeCreated(managingAdmin);
		registerSchedulableClassRows(new List<String> {FIRST_QUERIED_CLASS_NAME, SECOND_QUERIED_CLASS_NAME});
		UTIL_Cache.org().put(CTRL_ScheduledJob.CACHE_KEY_SCHEDULABLE_CLASSES, new List<String> {CACHED_CLASS_NAME});

		System.runAs(managingAdmin)
		{
			List<String> classNames = CTRL_ScheduledJob.getSchedulableClasses().classNames;

			Assert.areEqual(getExpectedNamesWithTheStoredName(), classNames, 'Expected the names of the query and of the stored list read back without its type');
		}
	}

	/**
	 * @description Tests that the list is sorted without regard to letter case, with names that start with a small letter,
	 * a capital letter, and a namespace and a dot. No class of this package is among them, so the order does not depend on
	 * the package's own namespace.
	 */
	@IsTest
	private static void shouldSortTheNamesWithoutRegardToLetterCase()
	{
		registerSchedulableClassRow(null, LAST_CLASS_NAME);
		registerSchedulableClassRow(null, CAPITAL_LETTER_CLASS_NAME);
		registerSchedulableClassRow(OTHER_PACKAGE_NAMESPACE, OTHER_PACKAGE_CLASS_NAME);
		registerSchedulableClassRow(null, SMALL_LETTER_CLASS_NAME);

		System.runAs(getManagingAdmin())
		{
			List<String> classNames = CTRL_ScheduledJob.getSchedulableClasses().classNames;

			List<String> expectedNames = new List<String>
			{
					SMALL_LETTER_CLASS_NAME,
					CAPITAL_LETTER_CLASS_NAME,
					OTHER_PACKAGE_NAMESPACE + UTIL_String.DOT + OTHER_PACKAGE_CLASS_NAME,
					LAST_CLASS_NAME
			};
			Assert.areEqual(expectedNames, classNames, 'Expected the names in name order without regard to letter case');
		}
	}

	/**
	 * @description Tests that a value under the org cache key that is not a list of names is ignored: the list holds the
	 * names of the query alone.
	 */
	@IsTest
	private static void shouldIgnoreAStoredValueThatIsNotAListOfNames()
	{
		registerSchedulableClassRows(new List<String> {SECOND_QUERIED_CLASS_NAME, FIRST_QUERIED_CLASS_NAME});
		UTIL_Cache.org().put(CTRL_ScheduledJob.CACHE_KEY_SCHEDULABLE_CLASSES, new Set<String> {CACHED_CLASS_NAME});

		System.runAs(getManagingAdmin())
		{
			List<String> classNames = CTRL_ScheduledJob.getSchedulableClasses().classNames;

			Assert.areEqual(new List<String> {FIRST_QUERIED_CLASS_NAME, SECOND_QUERIED_CLASS_NAME}, classNames, 'Expected the names of the query alone');
		}
	}

	/**
	 * @description Tests that a failed query is not caught, so the editor learns that the list could not be read. The
	 * editor then opens the field with no names, and a name can still be typed.
	 */
	@IsTest
	private static void shouldLetAFailedQueryReachTheEditor()
	{
		TST_Mock.throwsException(ApexTypeImplementor.SObjectType, UTIL_Random.randomName());

		System.runAs(getManagingAdmin())
		{
			try
			{
				CTRL_ScheduledJob.getSchedulableClasses();
				Assert.fail('Expected the failed query to reach the caller');
			}
			catch(Exception error)
			{
				Assert.isInstanceOfType(error, QueryException.class, 'Incorrect Exception Type');
			}
		}
	}

	/**
	 * @description Tests that the list is not stored in the org cache. Kern only reads the key, so after the read the key
	 * is still empty. The list itself is not empty, so the test cannot pass for a user who is refused the list.
	 */
	@IsTest
	private static void shouldNotStoreTheListInOrgCache()
	{
		UTIL_Cache.org().remove(CTRL_ScheduledJob.CACHE_KEY_SCHEDULABLE_CLASSES);

		System.runAs(getManagingAdmin())
		{
			List<String> classNames = CTRL_ScheduledJob.getSchedulableClasses().classNames;

			Assert.isFalse(classNames.isEmpty(), 'Expected at least one Schedulable class');
		}

		Assert.isNull(UTIL_Cache.org().get(CTRL_ScheduledJob.CACHE_KEY_SCHEDULABLE_CLASSES), 'Expected the org cache key to stay empty after the read');
	}

	/**
	 * @description Tests that opening the list loads none of its classes: the type resolver is never asked to find a
	 * class, even for a listed name that only a resolver could find.
	 */
	@IsTest
	private static void shouldNotLoadAnyClassToOpenTheList()
	{
		RecordingResolver resolver = putResolverInPlace();
		String unknownName = UTIL_Random.randomName();
		TST_Mock.of(ApexTypeImplementor.SObjectType).withOverride(ApexTypeImplementor.ClassName, unknownName).build();
		TST_Mock.of(ApexClass.SObjectType).withOverride(ApexClass.Name, unknownName).build();

		System.runAs(getManagingAdmin())
		{
			List<String> classNames = CTRL_ScheduledJob.getSchedulableClasses().classNames;

			Assert.isTrue(classNames.contains(unknownName), 'Expected the listed name in the list, but it is ' + classNames);
			Assert.areEqual(0, resolver.resolveCount, 'Expected the type resolver never to be asked to find a class');
		}
	}

	/**
	 * @description Tests that the list tells the editor that no type resolver is registered when there is none. The list
	 * itself is not empty, so the test cannot pass for a user who is refused the list.
	 */
	@IsTest
	private static void shouldTellTheEditorThatNoResolverIsRegistered()
	{
		TST_Mock.register(ClassTypeResolver__mdt.SObjectType, new List<SObject>());

		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.DTO_SchedulableClassList classList = CTRL_ScheduledJob.getSchedulableClasses();

			Assert.isFalse(classList.hasCustomResolver, 'Expected no type resolver to be reported');
			Assert.isFalse(classList.classNames.isEmpty(), 'Expected at least one Schedulable class');
		}
	}

	/**
	 * @description Tests that the list tells the editor that a type resolver is registered when there is one.
	 */
	@IsTest
	private static void shouldTellTheEditorThatAResolverIsRegistered()
	{
		putResolverInPlace();

		System.runAs(getManagingAdmin())
		{
			Assert.isTrue(CTRL_ScheduledJob.getSchedulableClasses().hasCustomResolver, 'Expected a type resolver to be reported');
		}
	}

	/**
	 * @description Tests that a type resolver that cannot be created counts as no resolver for the list. The names are still
	 * returned, and one error entry is written with the fixed fingerprint.
	 */
	@IsTest
	private static void shouldTellTheEditorThatNoResolverIsRegisteredWhenTheChainCannotBeBuilt()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		User managingAdmin = getManagingAdmin();
		registerResolverThatCannotBeCreated(managingAdmin);
		registerSchedulableClassRows(new List<String> {SECOND_QUERIED_CLASS_NAME, FIRST_QUERIED_CLASS_NAME});
		CTRL_ScheduledJob.DTO_SchedulableClassList classList;

		Test.startTest();

		System.runAs(managingAdmin)
		{
			classList = CTRL_ScheduledJob.getSchedulableClasses();
		}

		Test.stopTest();

		Assert.isFalse(classList.hasCustomResolver, 'Expected no type resolver to be reported');
		Assert.areEqual(new List<String> {FIRST_QUERIED_CLASS_NAME, SECOND_QUERIED_CLASS_NAME}, classList.classNames, 'Expected the names of the query');
		Assert.areEqual(1, countResolverFailureErrorEntries(), 'Expected one error entry with the fixed fingerprint');
	}

	/**
	 * @description Tests that a user who may not create or edit scheduled jobs is given no class names, even when classes
	 * match and a type resolver is registered.
	 */
	@IsTest
	private static void shouldReturnNoNamesToAUserWhoMayNotEditScheduledJobs()
	{
		putResolverInPlace();
		registerOrgClassRows(FEWER_MATCHES_THAN_THE_MAXIMUM);

		System.runAs(getRestrictedUser())
		{
			CTRL_ScheduledJob.DTO_ClassNameSearchResult result = CTRL_ScheduledJob.searchSchedulableClassNames(UTIL_Random.randomName(), new List<String>());

			Assert.isTrue(result.classNames.isEmpty(), 'Expected no names for a user who may not edit scheduled jobs, but the list is ' + result.classNames);
			Assert.isFalse(result.hasMoreMatches, 'Expected no more-matches flag for a user who may not edit scheduled jobs');
		}
	}

	/**
	 * @description Tests that a user who is not an administrator gets the matching names when a permission set lets them
	 * create and edit scheduled jobs. The user is on the Standard User profile and holds the Administrator permission set
	 * of the package.
	 */
	@IsTest
	private static void shouldReturnTheNamesToAStandardUserWhoMayEditScheduledJobs()
	{
		putResolverInPlace();
		List<String> orgClassNames = registerOrgClassRows(FEWER_MATCHES_THAN_THE_MAXIMUM);

		System.runAs(getEditorWithoutJobRunnerPermission())
		{
			CTRL_ScheduledJob.DTO_ClassNameSearchResult result = CTRL_ScheduledJob.searchSchedulableClassNames(UTIL_Random.randomName(), new List<String>());

			Assert.areEqual(orgClassNames, result.classNames, 'Expected every matching name');
		}
	}

	/**
	 * @description Tests that the search finds nothing when no type resolver is registered. Without one, the package
	 * cannot reach a class that is not global, so a search would only offer classes that fail their check.
	 */
	@IsTest
	private static void shouldReturnNoNamesWhenNoResolverIsRegistered()
	{
		TST_Mock.register(ClassTypeResolver__mdt.SObjectType, new List<SObject>());
		registerOrgClassRows(FEWER_MATCHES_THAN_THE_MAXIMUM);

		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.DTO_ClassNameSearchResult result = CTRL_ScheduledJob.searchSchedulableClassNames(UTIL_Random.randomName(), new List<String>());

			Assert.isTrue(result.classNames.isEmpty(), 'Expected no names when no type resolver is registered, but the list is ' + result.classNames);
			Assert.isFalse(result.hasMoreMatches, 'Expected no more-matches flag when no type resolver is registered');
		}
	}

	/**
	 * @description Tests that a type resolver that cannot be created counts as no resolver for the search, and that one
	 * error entry with a fixed fingerprint is written.
	 */
	@IsTest
	private static void shouldTreatAResolverThatCannotBeCreatedAsNoResolver()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		User managingAdmin = getManagingAdmin();
		registerResolverThatCannotBeCreated(managingAdmin);
		registerOrgClassRows(FEWER_MATCHES_THAN_THE_MAXIMUM);
		CTRL_ScheduledJob.DTO_ClassNameSearchResult result;

		Test.startTest();

		System.runAs(managingAdmin)
		{
			result = CTRL_ScheduledJob.searchSchedulableClassNames(UTIL_Random.randomName(), new List<String>());
		}

		Test.stopTest();

		Assert.isTrue(result.classNames.isEmpty(), 'Expected no names when the type resolver cannot be created, but the list is ' + result.classNames);
		Assert.areEqual(1, countResolverFailureErrorEntries(), 'Expected one error entry with the fixed fingerprint');
	}

	/**
	 * @description Tests that a term shorter than two characters finds nothing: a blank term, one character, and one
	 * character with spaces around it.
	 */
	@IsTest
	private static void shouldReturnNoNamesForATermShorterThanTwoCharacters()
	{
		putResolverInPlace();
		registerOrgClassRows(FEWER_MATCHES_THAN_THE_MAXIMUM);

		System.runAs(getManagingAdmin())
		{
			for(String term : new List<String> {BLANK_TERM, ONE_CHARACTER_TERM, ONE_CHARACTER_TERM_WITH_SPACES})
			{
				CTRL_ScheduledJob.DTO_ClassNameSearchResult result = CTRL_ScheduledJob.searchSchedulableClassNames(term, new List<String>());

				Assert.isTrue(result.classNames.isEmpty(), 'Expected no names for the term "' + term + '", but the list is ' + result.classNames);
			}
		}
	}

	/**
	 * @description Tests that a null term finds nothing and throws nothing.
	 */
	@IsTest
	private static void shouldReturnNoNamesForANullTerm()
	{
		putResolverInPlace();
		registerOrgClassRows(FEWER_MATCHES_THAN_THE_MAXIMUM);

		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.DTO_ClassNameSearchResult result = CTRL_ScheduledJob.searchSchedulableClassNames(null, new List<String>());

			Assert.isTrue(result.classNames.isEmpty(), 'Expected no names for a null term, but the list is ' + result.classNames);
		}
	}

	/**
	 * @description Tests that a null list of names the field already holds is read as an empty list: nothing is left out,
	 * and nothing is thrown.
	 */
	@IsTest
	private static void shouldSearchWhenNoHeldNamesAreGiven()
	{
		putResolverInPlace();
		List<String> orgClassNames = registerOrgClassRows(FEWER_MATCHES_THAN_THE_MAXIMUM);

		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.DTO_ClassNameSearchResult result = CTRL_ScheduledJob.searchSchedulableClassNames(UTIL_Random.randomName(), null);

			Assert.areEqual(orgClassNames, result.classNames, 'Expected every matching name');
		}
	}

	/**
	 * @description Tests that every matching name is returned, with no more-matches flag, when fewer than ten match.
	 */
	@IsTest
	private static void shouldReturnEveryNameWhenFewerThanTenMatch()
	{
		putResolverInPlace();
		List<String> orgClassNames = registerOrgClassRows(FEWER_MATCHES_THAN_THE_MAXIMUM);

		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.DTO_ClassNameSearchResult result = CTRL_ScheduledJob.searchSchedulableClassNames(UTIL_Random.randomName(), new List<String>());

			Assert.areEqual(orgClassNames, result.classNames, 'Expected every matching name');
			Assert.isFalse(result.hasMoreMatches, 'Expected no more-matches flag');
		}
	}

	/**
	 * @description Tests that exactly ten matches return ten names with no more-matches flag, because no other class
	 * matched.
	 */
	@IsTest
	private static void shouldReturnTenNamesWithoutTheFlagWhenExactlyTenMatch()
	{
		putResolverInPlace();
		List<String> orgClassNames = registerOrgClassRows(MAXIMUM_SEARCHED_CLASS_NAMES);

		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.DTO_ClassNameSearchResult result = CTRL_ScheduledJob.searchSchedulableClassNames(UTIL_Random.randomName(), new List<String>());

			Assert.areEqual(orgClassNames, result.classNames, 'Expected the ten matching names');
			Assert.isFalse(result.hasMoreMatches, 'Expected no more-matches flag');
		}
	}

	/**
	 * @description Tests that more than ten matches return the first ten names and the more-matches flag, so the editor can
	 * ask the user to keep typing.
	 */
	@IsTest
	private static void shouldReturnTenNamesAndTheFlagWhenMoreThanTenMatch()
	{
		putResolverInPlace();
		List<String> orgClassNames = registerOrgClassRows(MAXIMUM_SEARCHED_CLASS_NAMES + 1);

		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.DTO_ClassNameSearchResult result = CTRL_ScheduledJob.searchSchedulableClassNames(UTIL_Random.randomName(), new List<String>());

			orgClassNames.remove(MAXIMUM_SEARCHED_CLASS_NAMES);
			Assert.areEqual(orgClassNames, result.classNames, 'Expected the first ten matching names');
			Assert.isTrue(result.hasMoreMatches, 'Expected the more-matches flag');
		}
	}

	/**
	 * @description Tests that the search also finds a class in another namespace, and names it with its namespace, a dot
	 * and its name. That is the form the editor then checks and saves.
	 */
	@IsTest
	private static void shouldReturnAClassInAnotherNamespaceWithItsNamespace()
	{
		putResolverInPlace();
		registerNamespacedClassRow();

		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.DTO_ClassNameSearchResult result = CTRL_ScheduledJob.searchSchedulableClassNames(UTIL_Random.randomName(), new List<String>());

			Assert.areEqual(new List<String> {getOtherPackageQualifiedClassName()}, result.classNames, 'Expected the class with its namespace in front');
			Assert.isFalse(result.hasMoreMatches, 'Expected no more-matches flag');
		}
	}

	/**
	 * @description Tests that the names the editor gives to leave out reach the search: the class is found when nothing is
	 * left out, and not found when the field already shows it.
	 *
	 * The search reads the real class table. When this package has a namespace, its own classes are left out anyway, so
	 * nothing of it is found.
	 */
	@IsTest
	private static void shouldLeaveOutTheExcludedNames()
	{
		putResolverInPlace();
		String runtimeClassName = SEL_ApexClass.class.getName();
		String localClassName = runtimeClassName.contains(UTIL_String.DOT) ? runtimeClassName.substringAfterLast(UTIL_String.DOT) : runtimeClassName;
		CTRL_ScheduledJob.DTO_ClassNameSearchResult keptResult;
		CTRL_ScheduledJob.DTO_ClassNameSearchResult excludedResult;

		System.runAs(getManagingAdmin())
		{
			keptResult = CTRL_ScheduledJob.searchSchedulableClassNames(localClassName, new List<String>());
			excludedResult = CTRL_ScheduledJob.searchSchedulableClassNames(localClassName, new List<String> {runtimeClassName});
		}

		Assert.isFalse(excludedResult.classNames.contains(runtimeClassName), 'Expected the excluded class to be left out, but the list is ' + excludedResult.classNames);

		if(String.isBlank(UTIL_System.getManagedPackageNamespace()))
		{
			Assert.isTrue(keptResult.classNames.contains(runtimeClassName), 'Expected the class to be found when nothing is left out, but the list is ' + keptResult.classNames);
		}
		else
		{
			Assert.isFalse(keptResult.classNames.contains(runtimeClassName), 'Expected the classes of this package to be left out, but the list is ' + keptResult.classNames);
		}
	}

	/**
	 * @description Tests that a name with a namespace in front, as the search returns it, passes its check when the type
	 * resolver finds a Schedulable type for that name.
	 */
	@IsTest
	private static void shouldAnswerSchedulableForANamespacedNameTheSearchFound()
	{
		RecordingResolver resolver = putResolverInPlace();
		resolver.typesByClassName.put(getOtherPackageQualifiedClassName(), PlainSchedulable.class);
		registerNamespacedClassRow();
		CTRL_ScheduledJob.DTO_ClassNameCheck check;

		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.DTO_ClassNameSearchResult result = CTRL_ScheduledJob.searchSchedulableClassNames(UTIL_Random.randomName(), new List<String>());
			check = CTRL_ScheduledJob.checkSchedulableClassName(result.classNames[0]);
		}

		Assert.areEqual(CTRL_ScheduledJob.ClassNameCheckOutcome.SCHEDULABLE.name(), check.outcome, 'Expected the class to be schedulable');
	}

	/**
	 * @description Tests that a user who may not create or edit scheduled jobs gets no answer about a class.
	 */
	@IsTest
	private static void shouldAnswerNothingToAUserWhoMayNotEditScheduledJobs()
	{
		System.runAs(getRestrictedUser())
		{
			Assert.isNull(CTRL_ScheduledJob.checkSchedulableClassName(PlainSchedulable.class.getName()), 'Expected no answer');
		}
	}

	/**
	 * @description Tests that a user who is not an administrator gets an answer about a class when a permission set lets
	 * them create and edit scheduled jobs. The user is on the Standard User profile and holds the Administrator permission
	 * set of the package.
	 */
	@IsTest
	private static void shouldAnswerAStandardUserWhoMayEditScheduledJobs()
	{
		System.runAs(getEditorWithoutJobRunnerPermission())
		{
			CTRL_ScheduledJob.DTO_ClassNameCheck check = CTRL_ScheduledJob.checkSchedulableClassName(PlainSchedulable.class.getName());

			Assert.isNotNull(check, 'Expected an answer about the class');
			Assert.areEqual(CTRL_ScheduledJob.ClassNameCheckOutcome.SCHEDULABLE.name(), check.outcome, 'Expected the class to be schedulable');
		}
	}

	/**
	 * @description Tests that a blank name gets no answer.
	 */
	@IsTest
	private static void shouldAnswerNothingForABlankName()
	{
		System.runAs(getManagingAdmin())
		{
			Assert.isNull(CTRL_ScheduledJob.checkSchedulableClassName(BLANK_TERM), 'Expected no answer for a blank name');
		}
	}

	/**
	 * @description Tests that a name no class has is answered as not found.
	 */
	@IsTest
	private static void shouldAnswerNotFoundForANameNoClassHas()
	{
		String unknownName = UTIL_Random.randomName();

		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.DTO_ClassNameCheck check = CTRL_ScheduledJob.checkSchedulableClassName(unknownName);

			Assert.areEqual(CTRL_ScheduledJob.ClassNameCheckOutcome.NOT_FOUND.name(), check.outcome, 'Expected the name to be not found');
		}
	}

	/**
	 * @description Tests that a class that exists, and that no type resolver can find, is answered as not reachable.
	 */
	@IsTest
	private static void shouldAnswerNotReachableForAClassThatExistsAndNoResolverFinds()
	{
		putResolverInPlace();
		String hiddenName = UTIL_Random.randomName();
		TST_Mock.of(ApexClass.SObjectType).withOverride(ApexClass.Name, hiddenName).build();

		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.DTO_ClassNameCheck check = CTRL_ScheduledJob.checkSchedulableClassName(hiddenName);

			Assert.areEqual(CTRL_ScheduledJob.ClassNameCheckOutcome.NOT_REACHABLE.name(), check.outcome, 'Expected the class to be not reachable');
		}
	}

	/**
	 * @description Tests that a class whose loading throws a type error is answered as not compiling, with only the first
	 * line of the error message.
	 */
	@IsTest
	private static void shouldAnswerDoesNotCompileWithTheFirstLineOfTheError()
	{
		RecordingResolver resolver = putResolverInPlace();
		String brokenName = UTIL_Random.randomName();
		resolver.errorsByClassName.put(brokenName, new TypeException(COMPILE_ERROR_FIRST_LINE + UTIL_String.LF + COMPILE_ERROR_SECOND_LINE));

		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.DTO_ClassNameCheck check = CTRL_ScheduledJob.checkSchedulableClassName(brokenName);

			Assert.areEqual(CTRL_ScheduledJob.ClassNameCheckOutcome.DOES_NOT_COMPILE.name(), check.outcome, 'Expected the class not to compile');
			Assert.areEqual(COMPILE_ERROR_FIRST_LINE, check.compileError, 'Expected the first line of the error message');
		}
	}

	/**
	 * @description Tests that any other error thrown while the class is found is answered as not compiling, and never
	 * reaches the editor as an unhandled error.
	 */
	@IsTest
	private static void shouldAnswerDoesNotCompileWhenTheResolverThrowsAnyError()
	{
		RecordingResolver resolver = putResolverInPlace();
		String brokenName = UTIL_Random.randomName();
		resolver.errorsByClassName.put(brokenName, new NullPointerException());

		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.DTO_ClassNameCheck check = CTRL_ScheduledJob.checkSchedulableClassName(brokenName);

			Assert.areEqual(CTRL_ScheduledJob.ClassNameCheckOutcome.DOES_NOT_COMPILE.name(), check.outcome, 'Expected the class not to compile');
		}
	}

	/**
	 * @description Tests that a class that is found but does not implement Schedulable is answered as not schedulable.
	 */
	@IsTest
	private static void shouldAnswerNotSchedulableForAClassThatIsNotSchedulable()
	{
		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.DTO_ClassNameCheck check = CTRL_ScheduledJob.checkSchedulableClassName(SEL_ApexClass.class.getName());

			Assert.areEqual(CTRL_ScheduledJob.ClassNameCheckOutcome.NOT_SCHEDULABLE.name(), check.outcome, 'Expected the class not to be schedulable');
		}
	}

	/**
	 * @description Tests that a class that is found and implements Schedulable is answered as schedulable.
	 */
	@IsTest
	private static void shouldAnswerSchedulableForASchedulableClass()
	{
		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.DTO_ClassNameCheck check = CTRL_ScheduledJob.checkSchedulableClassName(PlainSchedulable.class.getName());

			Assert.areEqual(CTRL_ScheduledJob.ClassNameCheckOutcome.SCHEDULABLE.name(), check.outcome, 'Expected the class to be schedulable');
			Assert.isNull(check.compileError, 'Expected no compile error');
		}
	}

	/**
	 * @description Tests that an abstract class that implements Schedulable is answered as schedulable. The check creates no
	 * instance, so it cannot tell that the class is abstract; the editor refuses it when its parameters are read.
	 */
	@IsTest
	private static void shouldAnswerSchedulableForAnAbstractClassWithoutCreatingIt()
	{
		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.DTO_ClassNameCheck check = CTRL_ScheduledJob.checkSchedulableClassName(AbstractSchedulable.class.getName());

			Assert.areEqual(CTRL_ScheduledJob.ClassNameCheckOutcome.SCHEDULABLE.name(), check.outcome, 'Expected the abstract class to be schedulable');
		}
	}

	/**
	 * @description Tests that the check creates no instance of the class it checks, so the class's own code never runs.
	 */
	@IsTest
	private static void shouldNotCreateAnInstanceOfTheCheckedClass()
	{
		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.DTO_ClassNameCheck check = CTRL_ScheduledJob.checkSchedulableClassName(CountedSchedulable.class.getName());

			Assert.areEqual(CTRL_ScheduledJob.ClassNameCheckOutcome.SCHEDULABLE.name(), check.outcome, 'Expected the class to be schedulable');
			Assert.areEqual(0, countedSchedulableInstances, 'Expected no instance of the checked class');
		}
	}

	/**
	 * @description Tests that when the type resolvers cannot be created, the check goes on without them: a package class
	 * still passes, a class only a resolver could find is not reachable, and no answer says the class does not compile.
	 * One error entry with a fixed fingerprint is written.
	 *
	 * Log entries are saved for the second check only. The log event trigger that saves an entry builds the chain of type
	 * resolvers again, in the same test, as another user. If an entry were saved after the first check, the second check
	 * would find that chain already built and would not meet the failure.
	 */
	@IsTest
	private static void shouldCheckWithoutTheResolverWhenItsChainCannotBeBuilt()
	{
		TST_Factory.setupLoggerForTest();
		User managingAdmin = getManagingAdmin();
		registerResolverThatCannotBeCreated(managingAdmin);
		String hiddenName = UTIL_Random.randomName();
		TST_Mock.of(ApexClass.SObjectType).withOverride(ApexClass.Name, hiddenName).build();
		CTRL_ScheduledJob.DTO_ClassNameCheck packageClassCheck;
		CTRL_ScheduledJob.DTO_ClassNameCheck hiddenClassCheck;

		Test.startTest();

		System.runAs(managingAdmin)
		{
			packageClassCheck = CTRL_ScheduledJob.checkSchedulableClassName(SCHED_DeactivateUsers.class.getName());
			LOG_Builder.ignoreTestMode = true;
			hiddenClassCheck = CTRL_ScheduledJob.checkSchedulableClassName(hiddenName);
		}

		Test.stopTest();

		Assert.areEqual(CTRL_ScheduledJob.ClassNameCheckOutcome.SCHEDULABLE.name(), packageClassCheck.outcome, 'Expected the package class to be schedulable');
		Assert.areEqual(CTRL_ScheduledJob.ClassNameCheckOutcome.NOT_REACHABLE.name(), hiddenClassCheck.outcome, 'Expected the hidden class to be not reachable');
		Assert.areEqual(1, countResolverFailureErrorEntries(), 'Expected one error entry with the fixed fingerprint');
	}

	/**
	 * @description Tests that a class name typed in another letter case still finds the class and its parameters, which
	 * is how the editors check a name the list does not show.
	 */
	@IsTest
	private static void shouldAcceptATypedClassNameInAnyLetterCase()
	{
		List<DTO_ScheduledParameterDefinition> parameters = CTRL_ScheduledJob.getParameterDefinitions(SCHED_DeactivateUsers.class.getName().toLowerCase());

		Assert.isFalse(parameters.isEmpty(), 'A class name typed in lower case finds the class and its parameters');
	}

	/**
	 * @description Tests that a typed name of a class that is not Schedulable is refused, which is what the editors show
	 * under the class field.
	 */
	@IsTest
	private static void shouldRefuseATypedClassThatIsNotSchedulable()
	{
		try
		{
			CTRL_ScheduledJob.getParameterDefinitions(CTRL_ScheduledJob.class.getName());
			Assert.fail('A class that is not Schedulable must be refused');
		}
		catch(Exception error)
		{
			Assert.isInstanceOfType(error, AuraHandledException.class, 'Incorrect Exception Type');
		}
	}

	/**
	 * @description Tests that getParameterDefinitions returns parameters for an IF_Schedulable/SCHED_Base class.
	 */
	@IsTest
	private static void shouldReturnParameterDefinitionsForSchedulableConfig()
	{
		List<DTO_ScheduledParameterDefinition> parameters = CTRL_ScheduledJob.getParameterDefinitions(SCHED_DeactivateUsers.class.getName());

		Assert.isNotNull(parameters, 'Parameters should not be null for IF_Schedulable/SCHED_Base class');
		Assert.isFalse(parameters.isEmpty(), 'Parameters should not be empty');
	}

	/**
	 * @description Tests that getParameterDefinitions returns null for a plain Schedulable class.
	 */
	@IsTest
	private static void shouldReturnNullForPlainSchedulable()
	{
		List<DTO_ScheduledParameterDefinition> parameters = CTRL_ScheduledJob.getParameterDefinitions(PlainSchedulable.class.getName());

		Assert.isNull(parameters, 'Parameters should be null for plain Schedulable class');
	}

	/**
	 * @description Tests that getParameterDefinitions throws for an invalid class name.
	 */
	@IsTest
	private static void shouldThrowForInvalidClassName()
	{
		try
		{
			CTRL_ScheduledJob.getParameterDefinitions(UTIL_Random.randomName());
			Assert.fail('Should throw AuraHandledException');
		}
		catch(Exception error)
		{
			Assert.isInstanceOfType(error, AuraHandledException.class, 'Incorrect Exception Type');
		}
	}

	/**
	 * @description Tests that getParameterDefinitions returns null for a blank class name.
	 */
	@IsTest
	private static void shouldReturnNullForBlankClassName()
	{
		List<DTO_ScheduledParameterDefinition> parameters = CTRL_ScheduledJob.getParameterDefinitions('');

		Assert.isNull(parameters, 'Parameters should be null for blank class name');
	}

	/**
	 * @description Tests that saveRecord inserts a new ScheduledJob__c record.
	 */
	@IsTest
	private static void shouldInsertNewRecord()
	{
		CTRL_ScheduledJob.SaveRequest request = new CTRL_ScheduledJob.SaveRequest();
		request.schedulerName = 'Test Scheduler';
		request.className = PlainSchedulable.class.getName();
		request.cronExpression = '0 0 12 * * ?';
		request.isActive = false;
		request.description = 'Test description';
		request.parameters = new Map<String, String> {'param1' => 'value1'};

		Test.startTest();
		Id recordId = CTRL_ScheduledJob.saveRecord(JSON.serialize(request));
		Test.stopTest();

		Assert.isNotNull(recordId, 'Record ID should not be null after insert');
		ScheduledJob__c record = (ScheduledJob__c)new SEL_ScheduledJob().findById(recordId);
		Assert.areEqual('Test Scheduler', record.SchedulerName__c, 'Scheduler name should match');
		Assert.areEqual
				(
						new DTO_NameValues(new Map<String, String> {'param1' => 'value1'}).serialize(),
						record.Parameters__c,
						'Parameters should be stored as serialized DTO_NameValues'
				);
	}

	/**
	 * @description Tests that saveRecord updates an existing ScheduledJob__c record.
	 */
	@IsTest
	private static void shouldUpdateExistingRecord()
	{
		ScheduledJob__c existingRecord = TST_Factory.insertInactiveScheduledJob(PlainSchedulable.class.getName());

		CTRL_ScheduledJob.SaveRequest request = new CTRL_ScheduledJob.SaveRequest();
		request.recordId = existingRecord.Id;
		request.schedulerName = 'Updated Name';
		request.className = PlainSchedulable.class.getName();
		request.cronExpression = '0 0 6 * * ?';
		request.isActive = false;
		request.description = 'Updated description';
		request.parameters = new Map<String, String> {'param1' => 'updated'};

		Test.startTest();
		Id recordId = CTRL_ScheduledJob.saveRecord(JSON.serialize(request));
		Test.stopTest();

		Assert.areEqual(existingRecord.Id, recordId, 'Record ID should match existing record');
		ScheduledJob__c record = (ScheduledJob__c)new SEL_ScheduledJob().findById(recordId);
		Assert.areEqual('Updated Name', record.SchedulerName__c, 'Scheduler name should be updated');
		Assert.areEqual
				(
						new DTO_NameValues(new Map<String, String> {'param1' => 'updated'}).serialize(),
						record.Parameters__c,
						'Parameters should be stored as serialized DTO_NameValues'
				);
	}

	/**
	 * @description Tests that saveRecord activates an inactive record and schedules the job.
	 */
	@IsTest
	private static void shouldActivateInactiveRecord()
	{
		ScheduledJob__c existingRecord = TST_Factory.insertInactiveScheduledJob(PlainSchedulable.class.getName());

		CTRL_ScheduledJob.SaveRequest request = new CTRL_ScheduledJob.SaveRequest();
		request.recordId = existingRecord.Id;
		request.schedulerName = 'Activated Job';
		request.className = PlainSchedulable.class.getName();
		request.cronExpression = '0 0 3 * * ?';
		request.isActive = true;
		request.description = 'Activation test';
		request.parameters = new Map<String, String>();

		Test.startTest();
		Id recordId = CTRL_ScheduledJob.saveRecord(JSON.serialize(request));
		Test.stopTest();

		ScheduledJob__c record = (ScheduledJob__c)new SEL_ScheduledJob().findById(recordId);
		Assert.isTrue(record.IsActive__c, 'Record should be active');
		Assert.isNotNull(record.ScheduledJobId__c, 'Active record should have a ScheduledJobId');
	}

	/**
	 * @description Tests that saveRecord stores null Parameters__c when parameters map is empty.
	 */
	@IsTest
	private static void shouldStoreNullParametersWhenEmpty()
	{
		CTRL_ScheduledJob.SaveRequest request = new CTRL_ScheduledJob.SaveRequest();
		request.schedulerName = 'Empty Params';
		request.className = PlainSchedulable.class.getName();
		request.cronExpression = '0 0 12 * * ?';
		request.isActive = false;
		request.parameters = new Map<String, String>();

		Test.startTest();
		Id recordId = CTRL_ScheduledJob.saveRecord(JSON.serialize(request));
		Test.stopTest();

		ScheduledJob__c record = (ScheduledJob__c)new SEL_ScheduledJob().findById(recordId);
		Assert.isNull(record.Parameters__c, 'Empty parameters should store null');
	}

	/**
	 * @description Tests that saveRecord stores null Parameters__c when parameters is null.
	 */
	@IsTest
	private static void shouldStoreNullParametersWhenNull()
	{
		CTRL_ScheduledJob.SaveRequest request = new CTRL_ScheduledJob.SaveRequest();
		request.schedulerName = 'Null Params';
		request.className = PlainSchedulable.class.getName();
		request.cronExpression = '0 0 12 * * ?';
		request.isActive = false;
		request.parameters = null;

		Test.startTest();
		Id recordId = CTRL_ScheduledJob.saveRecord(JSON.serialize(request));
		Test.stopTest();

		ScheduledJob__c record = (ScheduledJob__c)new SEL_ScheduledJob().findById(recordId);
		Assert.isNull(record.Parameters__c, 'Null parameters should store null');
	}

	/**
	 * @description Tests that saveRecord populates Timezone__c with the running user's timezone when no explicit timezone is provided.
	 */
	@IsTest
	private static void shouldPopulateTimezoneOnInsert()
	{
		CTRL_ScheduledJob.SaveRequest request = new CTRL_ScheduledJob.SaveRequest();
		request.schedulerName = 'Timezone Test';
		request.className = PlainSchedulable.class.getName();
		request.cronExpression = '0 0 12 * * ?';
		request.isActive = false;

		Test.startTest();
		Id recordId = CTRL_ScheduledJob.saveRecord(JSON.serialize(request));
		Test.stopTest();

		ScheduledJob__c record = (ScheduledJob__c)new SEL_ScheduledJob().findById(recordId);
		Assert.areEqual(UserInfo.getTimeZone().getID(), record.Timezone__c, 'Timezone should default to running user timezone');
	}

	/**
	 * @description Tests that saveRecord stores the explicit timezone when provided in the request.
	 */
	@IsTest
	private static void shouldUseExplicitTimezoneWhenProvided()
	{
		CTRL_ScheduledJob.SaveRequest request = new CTRL_ScheduledJob.SaveRequest();
		request.schedulerName = 'Explicit TZ';
		request.className = PlainSchedulable.class.getName();
		request.cronExpression = '0 0 12 * * ?';
		request.isActive = false;
		request.timezone = 'America/New_York';

		Test.startTest();
		Id recordId = CTRL_ScheduledJob.saveRecord(JSON.serialize(request));
		Test.stopTest();

		ScheduledJob__c record = (ScheduledJob__c)new SEL_ScheduledJob().findById(recordId);
		Assert.areEqual('America/New_York', record.Timezone__c, 'Timezone should match the explicitly provided value');
	}

	/**
	 * @description Tests that saving an existing job with no time zone in the request keeps the time zone the job was
	 * saved with, rather than moving the job to the time zone of the user who saves it.
	 */
	@IsTest
	private static void shouldKeepTheStoredTimezoneWhenAnEditSendsNone()
	{
		System.runAs(getManagingAdmin())
		{
			Assert.areNotEqual(OTHER_TIMEZONE, UserInfo.getTimeZone().getID(), 'Expected the saving user to be in another time zone than the job');
			ScheduledJob__c existingRecord = insertJobRunnerRecordInTimezone(OTHER_TIMEZONE);
			Map<String, Object> request = newRequestWithoutJobRunnerSettings(existingRecord.Id);
			Assert.isFalse(request.containsKey(TIMEZONE_KEY), 'Expected the request to send no time zone');

			Id savedId = CTRL_ScheduledJob.saveRecord(JSON.serialize(request));

			ScheduledJob__c saved = (ScheduledJob__c)new SEL_ScheduledJob().findById(savedId);
			Assert.areEqual(OTHER_TIMEZONE, saved.Timezone__c, 'Expected the job to keep the time zone it was saved with');
		}
	}

	/**
	 * @description Tests that a user without the job runner permission, in another time zone than the job, can change only
	 * the description of a job on the job runner when the request sends no time zone. Changing the time zone of such a job
	 * needs the permission, so the save must not move the job to the user's time zone.
	 */
	@IsTest
	private static void saveRecordLetsAUserWithoutTheJobRunnerPermissionInAnotherTimezoneChangeOnlyTheDescription()
	{
		ScheduledJob__c existingRecord;
		Id savedId;

		System.runAs(getManagingAdmin())
		{
			existingRecord = (ScheduledJob__c)new SEL_ScheduledJob().findById(insertJobRunnerRecordInTimezone(OTHER_TIMEZONE).Id);
		}

		System.runAs(getEditorWithoutJobRunnerPermission())
		{
			Assert.isFalse(UTIL_ScheduledJobRunner.hasManagePermission(), 'Expected the Standard User to hold no job runner manage permission');
			Assert.areNotEqual(OTHER_TIMEZONE, UserInfo.getTimeZone().getID(), 'Expected the saving user to be in another time zone than the job');
			Map<String, Object> request = (Map<String, Object>)JSON.deserializeUntyped(newDescriptionOnlyRequest(existingRecord));
			request.remove(TIMEZONE_KEY);
			savedId = CTRL_ScheduledJob.saveRecord(JSON.serialize(request));
		}

		ScheduledJob__c saved = (ScheduledJob__c)new SEL_ScheduledJob().findById(savedId);
		Assert.areEqual(EDITED_DESCRIPTION, saved.Description__c, 'Expected the new description to be saved');
		Assert.areEqual(OTHER_TIMEZONE, saved.Timezone__c, 'Expected the job to keep the time zone it was saved with');
	}

	/**
	 * @description Tests that getUserTimezone returns the running user's timezone ID.
	 */
	@IsTest
	private static void shouldReturnUserTimezone()
	{
		String result = CTRL_ScheduledJob.getUserTimezone();

		Assert.areEqual(UserInfo.getTimeZone().getID(), result, 'Should return running user timezone ID');
	}

	/**
	 * @description Tests that saveRecord persists the execution mode, the run priority and the overlap policy, and
	 * that a blank mode and a blank policy save with their defaults.
	 */
	@IsTest
	private static void saveRecordPersistsTheModeThePriorityAndThePolicyAndDefaultsThemForOwnMode()
	{
		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.SaveRequest request = new CTRL_ScheduledJob.SaveRequest();
			request.schedulerName = 'On the runner';
			request.className = SCHED_PurgeRecords.class.getName();
			request.cronExpression = '0 */5 * * * ?';
			request.isActive = true;
			request.timezone = 'UTC';
			request.parameters = new Map<String, String> {SCHED_PurgeRecords.REQUIRED_PARAMETER_OBJECT_NAME => UTIL_SObjectDescribe.getObjectNameFromType(LogEntry__c.SObjectType)};
			request.executionMode = UTIL_ScheduledJobRunner.EXECUTION_MODE_JOB_RUNNER;
			request.runPriority = 3;
			request.overlapPolicy = UTIL_ScheduledJobRunner.OVERLAP_POLICY_ALLOW;

			Id savedId = CTRL_ScheduledJob.saveRecord(JSON.serialize(request));

			ScheduledJob__c saved = (ScheduledJob__c)new SEL_ScheduledJob().findById(savedId);
			Assert.areEqual(UTIL_ScheduledJobRunner.EXECUTION_MODE_JOB_RUNNER, saved.ExecutionMode__c, 'the mode is saved');
			Assert.areEqual(3, saved.RunPriority__c, 'the priority is saved');
			Assert.areEqual(UTIL_ScheduledJobRunner.OVERLAP_POLICY_ALLOW, saved.OverlapPolicy__c, 'the policy is saved');
			Assert.isNotNull(saved.NextRunAt__c, 'the trigger seeded the cursor through the real save path');

			CTRL_ScheduledJob.SaveRequest ownMode = new CTRL_ScheduledJob.SaveRequest();
			ownMode.schedulerName = 'Own slot';
			ownMode.className = SCHED_PurgeRecords.class.getName();
			ownMode.cronExpression = '0 0 2 * * ?';
			ownMode.isActive = false;
			ownMode.parameters = request.parameters;
			ScheduledJob__c savedOwn = (ScheduledJob__c)new SEL_ScheduledJob().findById(CTRL_ScheduledJob.saveRecord(JSON.serialize(ownMode)));
			Assert.areEqual(UTIL_ScheduledJobRunner.EXECUTION_MODE_OWN_SCHEDULED_JOB, savedOwn.ExecutionMode__c, 'a blank mode saves as own mode');
			Assert.areEqual(UTIL_ScheduledJobRunner.OVERLAP_POLICY_SKIP, savedOwn.OverlapPolicy__c, 'a blank policy saves as Skip');
		}
	}

	/**
	 * @description Tests that saving an existing job with a request that names none of the job runner settings leaves
	 * all three as they are, so a user who cannot read them does not move the job off the job runner.
	 */
	@IsTest
	private static void saveRecordKeepsTheJobRunnerSettingsAnUpdateDoesNotName()
	{
		System.runAs(getManagingAdmin())
		{
			ScheduledJob__c existingRecord = insertJobRunnerRecord();

			Id savedId = CTRL_ScheduledJob.saveRecord(JSON.serialize(newRequestWithoutJobRunnerSettings(existingRecord.Id)));

			ScheduledJob__c saved = (ScheduledJob__c)new SEL_ScheduledJob().findById(savedId);
			Assert.areEqual(UTIL_ScheduledJobRunner.EXECUTION_MODE_JOB_RUNNER, saved.ExecutionMode__c, 'Expected the job to stay on the job runner');
			Assert.areEqual(STORED_RUN_PRIORITY, saved.RunPriority__c, 'Expected the run priority to stay as it was');
			Assert.areEqual(UTIL_ScheduledJobRunner.OVERLAP_POLICY_ALLOW, saved.OverlapPolicy__c, 'Expected the overlap policy to stay as it was');
		}
	}

	/**
	 * @description Tests that saving an existing job with a request that names the run priority in another letter case
	 * (a capital R) still writes it, as a new job's save does.
	 */
	@IsTest
	private static void saveRecordWritesTheRunPriorityAnUpdateNamesInAnotherLetterCase()
	{
		System.runAs(getManagingAdmin())
		{
			ScheduledJob__c existingRecord = insertJobRunnerRecord();
			Map<String, Object> request = newRequestWithoutJobRunnerSettings(existingRecord.Id);
			request.put(RUN_PRIORITY_KEY_WITH_CAPITAL_LETTER, CHANGED_RUN_PRIORITY);

			Id savedId = CTRL_ScheduledJob.saveRecord(JSON.serialize(request));

			ScheduledJob__c saved = (ScheduledJob__c)new SEL_ScheduledJob().findById(savedId);
			Assert.areEqual(CHANGED_RUN_PRIORITY, saved.RunPriority__c, 'Expected the run priority to be written');
		}
	}

	/**
	 * @description Tests that a user without the job runner permission can save a request for an existing job runner job
	 * that carries the stored name, class, schedule and time zone, a new description and none of the job runner settings.
	 * The save changes only the description, and the job stays on the job runner with its settings.
	 */
	@IsTest
	private static void saveRecordKeepsTheJobRunnerSettingsForAUserWithoutTheJobRunnerPermission()
	{
		ScheduledJob__c existingRecord;
		Id savedId;

		System.runAs(getManagingAdmin())
		{
			existingRecord = (ScheduledJob__c)new SEL_ScheduledJob().findById(insertJobRunnerRecord().Id);
		}

		User editorWithoutJobRunnerPermission = getEditorWithoutJobRunnerPermission();
		Assert.isFalse
				(
						SEL_CustomPermission.hasPackagePermission(editorWithoutJobRunnerPermission.Id, UTIL_ScheduledJobRunner.MANAGE_JOB_RUNNER_CUSTOM_PERMISSION_NAME),
						'This org grants ' +
						UTIL_ScheduledJobRunner.MANAGE_JOB_RUNNER_CUSTOM_PERMISSION_NAME +
						' to the Standard User profile (an all-users package install), so no user without it exists to save as; ' +
						'run this suite in an org installed for admins only'
				);

		System.runAs(editorWithoutJobRunnerPermission)
		{
			Assert.isFalse(UTIL_ScheduledJobRunner.hasManagePermission(), 'Expected the Standard User to hold no job runner manage permission');
			savedId = CTRL_ScheduledJob.saveRecord(newDescriptionOnlyRequest(existingRecord));
		}

		ScheduledJob__c saved = (ScheduledJob__c)new SEL_ScheduledJob().findById(savedId);
		Assert.areEqual(EDITED_DESCRIPTION, saved.Description__c, 'Expected the new description to be saved');
		Assert.areEqual(UTIL_ScheduledJobRunner.EXECUTION_MODE_JOB_RUNNER, saved.ExecutionMode__c, 'Expected the job to stay on the job runner');
		Assert.areEqual(STORED_RUN_PRIORITY, saved.RunPriority__c, 'Expected the run priority to stay as it was');
		Assert.areEqual(UTIL_ScheduledJobRunner.OVERLAP_POLICY_ALLOW, saved.OverlapPolicy__c, 'Expected the overlap policy to stay as it was');
	}

	/**
	 * @description Tests that saving an existing job with a request that names the run priority with no value clears
	 * the run priority, and leaves the two job runner settings the request does not name as they are.
	 */
	@IsTest
	private static void saveRecordClearsTheRunPriorityAnUpdateSendsWithNoValue()
	{
		System.runAs(getManagingAdmin())
		{
			ScheduledJob__c existingRecord = insertJobRunnerRecord();
			Map<String, Object> request = newRequestWithoutJobRunnerSettings(existingRecord.Id);
			request.put(RUN_PRIORITY_KEY, null);

			Id savedId = CTRL_ScheduledJob.saveRecord(JSON.serialize(request));

			ScheduledJob__c saved = (ScheduledJob__c)new SEL_ScheduledJob().findById(savedId);
			Assert.isNull(saved.RunPriority__c, 'Expected a run priority sent with no value to be cleared');
			Assert.areEqual(UTIL_ScheduledJobRunner.EXECUTION_MODE_JOB_RUNNER, saved.ExecutionMode__c, 'Expected the job to stay on the job runner');
			Assert.areEqual(UTIL_ScheduledJobRunner.OVERLAP_POLICY_ALLOW, saved.OverlapPolicy__c, 'Expected the overlap policy to stay as it was');
		}
	}

	/**
	 * @description Tests that a new job saved with a request that names none of the job runner settings gets the
	 * defaults: it runs as its own scheduled job, with overlap policy Skip and no run priority.
	 */
	@IsTest
	private static void saveRecordGivesANewJobTheDefaultJobRunnerSettings()
	{
		Id savedId = CTRL_ScheduledJob.saveRecord(JSON.serialize(newRequestWithoutJobRunnerSettings(null)));

		ScheduledJob__c saved = (ScheduledJob__c)new SEL_ScheduledJob().findById(savedId);
		Assert.areEqual(UTIL_ScheduledJobRunner.EXECUTION_MODE_OWN_SCHEDULED_JOB, saved.ExecutionMode__c, 'Expected a new job to run as its own scheduled job');
		Assert.areEqual(UTIL_ScheduledJobRunner.OVERLAP_POLICY_SKIP, saved.OverlapPolicy__c, 'Expected a new job to have overlap policy Skip');
		Assert.isNull(saved.RunPriority__c, 'Expected a new job to have no run priority');
	}

	/**
	 * @description Tests that previewNextRun uses the same evaluator as the job runner's check and returns null for
	 * an invalid or a never-firing expression.
	 */
	@IsTest
	private static void previewNextRunUsesTheSameEvaluatorAsTheJobRunnersCheckAndReturnsNullForAnInvalidExpression()
	{
		Datetime preview = CTRL_ScheduledJob.previewNextRun('0 */15 * * * ?', 'UTC');

		Assert.isNotNull(preview, 'a valid expression previews');
		Assert.isTrue(preview > Datetime.now() && preview <= Datetime.now().addMinutes(15), 'within the next quarter hour');
		Assert.areEqual(0, Math.mod(preview.minuteGmt(), 15), 'on a quarter-hour mark, the same evaluator as the job runner\'s check');
		Assert.isNull(CTRL_ScheduledJob.previewNextRun('0 61 * * * ?', 'UTC'), 'an invalid expression previews nothing');
		Assert.isNull(CTRL_ScheduledJob.previewNextRun('0 0 12 * * ? 2020', 'UTC'), 'an expression that never fires previews nothing');
	}

	/**
	 * @description Tests that runNow wraps a refusal in an AuraHandledException that keeps its message.
	 */
	@IsTest
	private static void runNowWrapsARefusalInAnAuraHandledExceptionThatKeepsItsMessage()
	{
		System.runAs(getManagingAdmin())
		{
			TRG_Base.bypass(ScheduledJob__c.SObjectType);
			String logEntryObjectName = UTIL_SObjectDescribe.getObjectNameFromType(LogEntry__c.SObjectType);
			Map<String, String> ownModeParameters = new Map<String, String> {SCHED_PurgeRecords.REQUIRED_PARAMETER_OBJECT_NAME => logEntryObjectName};
			ScheduledJob__c ownMode = TST_Factory.insertScheduledJob(SCHED_PurgeRecords.class.getName(), ownModeParameters);
			TRG_Base.clearBypass(ScheduledJob__c.SObjectType);
			try
			{
				CTRL_ScheduledJob.runNow(ownMode.Id);
				Assert.fail('an own-mode record has no Run now');
			}
			catch(AuraHandledException refusal)
			{
				Assert.areEqual(System.Label.ScheduledJob_RunNowOnlyForJobRunnerRecords, refusal.getMessage(), 'the label text reaches the client');
			}
		}
	}

	/**
	 * @description Tests that getJobRunnerState reports an active runner and the running user's permission.
	 */
	@IsTest
	private static void getJobRunnerStateReportsAnActiveRunnerAndThePermission()
	{
		System.runAs(getManagingAdmin())
		{
			CTRL_ScheduledJob.DTO_JobRunnerState before = CTRL_ScheduledJob.getJobRunnerState();
			Assert.isFalse(before.isActive, 'no runner yet');
			Assert.isTrue(before.canManage, 'the managing admin may manage');

			Test.startTest();
			CTRL_HealthCheck.activateJobRunner(15);
			Test.stopTest();

			CTRL_ScheduledJob.DTO_JobRunnerState after = CTRL_ScheduledJob.getJobRunnerState();
			Assert.isTrue(after.isActive, 'the runner is active');
			Assert.areEqual(15, after.checkIntervalMinutes, 'at fifteen minutes');
		}
	}

	/**
	 * @description Tests that findLastRunLogEntryId answers with the newest log entry written against the record,
	 * and with nothing for a record that has none.
	 */
	@IsTest
	private static void findLastRunLogEntryIdAnswersWithTheNewestEntryWrittenAgainstTheRecord()
	{
		Id recordId = UTIL_Random.randomId(ScheduledJob__c.SObjectType);
		TST_Builder.of(LogEntry__c.SObjectType).withOverride(LogEntry__c.RecordId__c, recordId).build();
		LogEntry__c newest = (LogEntry__c)TST_Builder.of(LogEntry__c.SObjectType).withOverride(LogEntry__c.RecordId__c, recordId).build();

		Id foundId = CTRL_ScheduledJob.findLastRunLogEntryId(recordId);

		Assert.areEqual(newest.Id, foundId, 'the newest entry written against the record is the one the link opens');
		Assert.isNull(CTRL_ScheduledJob.findLastRunLogEntryId(UTIL_Random.randomId(ScheduledJob__c.SObjectType)), 'a record with no entry has nothing to open');
	}

	/**
	 * @description Tests that findLastRunLogEntryId answers with nothing for a user who may not read log entries,
	 * even though an entry exists for the record.
	 */
	@IsTest
	private static void findLastRunLogEntryIdAnswersWithNothingForAUserWhoMayNotReadLogEntries()
	{
		Id recordId = UTIL_Random.randomId(ScheduledJob__c.SObjectType);
		TST_Builder.of(LogEntry__c.SObjectType).withOverride(LogEntry__c.RecordId__c, recordId).build();

		System.runAs(getRestrictedUser())
		{
			Assert.isNull(CTRL_ScheduledJob.findLastRunLogEntryId(recordId), 'a user who cannot read log entries is offered nothing to open');
		}
	}

	/**
	 * @description Inserts an inactive job that runs on the job runner, with run priority 5, overlap policy Allow and
	 * time zone UTC.
	 *
	 * @return The inserted job.
	 */
	private static ScheduledJob__c insertJobRunnerRecord()
	{
		return insertJobRunnerRecordInTimezone(STORED_TIMEZONE);
	}

	/**
	 * @description Inserts an inactive job that runs on the job runner, with run priority 5, overlap policy Allow and the
	 * given time zone.
	 *
	 * @param timezone The time zone the job is saved with.
	 *
	 * @return The inserted job.
	 */
	private static ScheduledJob__c insertJobRunnerRecordInTimezone(String timezone)
	{
		return (ScheduledJob__c)TST_Builder.of(ScheduledJob__c.SObjectType)
				.withOverride(ScheduledJob__c.SchedulerName__c, UTIL_Random.randomName())
				.withOverride(ScheduledJob__c.ClassName__c, PlainSchedulable.class.getName())
				.withOverride(ScheduledJob__c.CronExpression__c, NOON_EVERY_DAY)
				.withOverride(ScheduledJob__c.IsActive__c, false)
				.withOverride(ScheduledJob__c.ExecutionMode__c, UTIL_ScheduledJobRunner.EXECUTION_MODE_JOB_RUNNER)
				.withOverride(ScheduledJob__c.RunPriority__c, STORED_RUN_PRIORITY)
				.withOverride(ScheduledJob__c.OverlapPolicy__c, UTIL_ScheduledJobRunner.OVERLAP_POLICY_ALLOW)
				.withOverride(ScheduledJob__c.Timezone__c, timezone)
				.build();
	}

	/**
	 * @description Builds a save request that changes only the description of a saved job. The request carries the job's
	 * stored name, class, schedule, time zone and active flag, and names none of the three job runner settings.
	 *
	 * @param storedRecord The job as it is stored.
	 *
	 * @return The request as JSON.
	 */
	private static String newDescriptionOnlyRequest(ScheduledJob__c storedRecord)
	{
		CTRL_ScheduledJob.SaveRequest request = new CTRL_ScheduledJob.SaveRequest();
		request.recordId = storedRecord.Id;
		request.schedulerName = storedRecord.SchedulerName__c;
		request.className = storedRecord.ClassName__c;
		request.cronExpression = storedRecord.CronExpression__c;
		request.timezone = storedRecord.Timezone__c;
		request.isActive = storedRecord.IsActive__c;
		request.description = EDITED_DESCRIPTION;

		return JSON.serialize(request, true);
	}

	/**
	 * @description Builds the request a save sends when it names only the job's name, class and schedule (and the
	 * record id, for an existing job), and none of the three job runner settings.
	 *
	 * @param recordId The job to update, or null to insert a new one.
	 *
	 * @return The request as a map of names to values.
	 */
	private static Map<String, Object> newRequestWithoutJobRunnerSettings(Id recordId)
	{
		CTRL_ScheduledJob.SaveRequest request = new CTRL_ScheduledJob.SaveRequest();
		request.recordId = recordId;
		request.schedulerName = UTIL_Random.randomName();
		request.className = PlainSchedulable.class.getName();
		request.cronExpression = NOON_EVERY_DAY;

		return (Map<String, Object>)JSON.deserializeUntyped(JSON.serialize(request, true));
	}

	/**
	 * @description Registers one mocked ApexTypeImplementor row for each class name, with no namespace, so the query of
	 * Schedulable classes returns them.
	 *
	 * @param classNames The class names of the rows.
	 */
	private static void registerSchedulableClassRows(List<String> classNames)
	{
		for(String className : classNames)
		{
			registerSchedulableClassRow(null, className);
		}
	}

	/**
	 * @description Registers one mocked ApexTypeImplementor row, so the query of Schedulable classes returns it.
	 *
	 * @param namespacePrefix The namespace of the class, or blank for a class with no namespace.
	 * @param className The class name without its namespace.
	 */
	private static void registerSchedulableClassRow(String namespacePrefix, String className)
	{
		TST_Mock.MockBuilder rowBuilder = TST_Mock.of(ApexTypeImplementor.SObjectType).withOverride(ApexTypeImplementor.ClassName, className);

		if(String.isNotBlank(namespacePrefix))
		{
			rowBuilder.withOverride(ApexTypeImplementor.ClassNamespacePrefix, namespacePrefix);
		}

		rowBuilder.build();
	}

	/**
	 * @description The list the open read is expected to return when the query gives FIRST_QUERIED_CLASS_NAME and
	 * SECOND_QUERIED_CLASS_NAME and the org cache holds CACHED_CLASS_NAME. In an org with no org cache room nothing can be
	 * stored, so the list holds the names of the query alone.
	 *
	 * @return The expected names, in name order without regard to letter case.
	 */
	private static List<String> getExpectedNamesWithTheStoredName()
	{
		if(UTIL_Cache.isOrgAllocated())
		{
			return new List<String> {FIRST_QUERIED_CLASS_NAME, CACHED_CLASS_NAME, SECOND_QUERIED_CLASS_NAME};
		}

		return new List<String> {FIRST_QUERIED_CLASS_NAME, SECOND_QUERIED_CLASS_NAME};
	}

	/**
	 * @description Registers mocked ApexClass rows with random class names, so the search of class names returns them.
	 *
	 * @param rowCount How many rows to register.
	 *
	 * @return The class names of the rows in the order the search returns them: name order, without regard to letter case,
	 * as the query sorts them.
	 */
	private static List<String> registerOrgClassRows(Integer rowCount)
	{
		Map<String, String> classNamesByLowerCaseName = new Map<String, String>();

		for(Integer index = 0; index < rowCount; index++)
		{
			String className = UTIL_Random.randomName();
			TST_Mock.of(ApexClass.SObjectType).withOverride(ApexClass.Name, className).build();
			classNamesByLowerCaseName.put(className.toLowerCase(), className);
		}

		List<String> lowerCaseNames = new List<String>(classNamesByLowerCaseName.keySet());
		lowerCaseNames.sort();
		List<String> classNames = new List<String>();

		for(String lowerCaseName : lowerCaseNames)
		{
			classNames.add(classNamesByLowerCaseName.get(lowerCaseName));
		}

		return classNames;
	}

	/**
	 * @description Registers one mocked ApexClass row for a class of another installed package, with its namespace, so the
	 * search of class names returns it.
	 */
	private static void registerNamespacedClassRow()
	{
		TST_Mock.of(ApexClass.SObjectType)
				.withOverride(ApexClass.Name, OTHER_PACKAGE_CLASS_NAME)
				.withOverride(ApexClass.NamespacePrefix, OTHER_PACKAGE_NAMESPACE)
				.build();
	}

	/**
	 * @description Gives the name of the class of another installed package with its namespace, a dot and its name.
	 *
	 * @return The class name with its namespace in front.
	 */
	private static String getOtherPackageQualifiedClassName()
	{
		return OTHER_PACKAGE_NAMESPACE + UTIL_String.DOT + OTHER_PACKAGE_CLASS_NAME;
	}

	/**
	 * @description Puts a test type resolver in place of the org's resolvers, so the package sees a registered resolver.
	 *
	 * @return The test resolver, which counts the classes it is asked to find.
	 */
	private static RecordingResolver putResolverInPlace()
	{
		RecordingResolver resolver = new RecordingResolver();
		UTIL_TypeResolver.customResolver = resolver;
		return resolver;
	}

	/**
	 * @description Registers a mocked ClassTypeResolver__mdt record that names a test resolver class that throws when it is
	 * created by the given user, so building the chain of type resolvers fails for that user.
	 *
	 * It fails for that user only. The log event trigger, which saves the error entry, also builds the chain. If the chain
	 * failed there too, no entry would be saved.
	 *
	 * @param refusingUser The user for whom the resolver cannot be created.
	 */
	private static void registerResolverThatCannotBeCreated(User refusingUser)
	{
		resolverRefusingUserId = refusingUser.Id;
		TST_Mock.of(ClassTypeResolver__mdt.SObjectType).withOverride(ClassTypeResolver__mdt.ClassName__c, UnbuildableResolver.class.getName()).build();
	}

	/**
	 * @description Counts the saved error entries that carry the fingerprint the controller gives a type resolver failure.
	 *
	 * @return How many such entries were saved.
	 */
	private static Integer countResolverFailureErrorEntries()
	{
		String detailFingerprint = TRG_PersistLogEntry.PREFIX_DETAIL + CTRL_ScheduledJob.TYPE_RESOLVER_FAILURE_FINGERPRINT;
		Integer entryCount = 0;

		for(LogEntry__c entry : new SEL_LogEntry().getAll())
		{
			if(detailFingerprint.equals(entry.Fingerprint__c) && LoggingLevel.ERROR.name().equals(entry.LogLevel__c))
			{
				entryCount++;
			}
		}

		return entryCount;
	}

	/**
	 * @description Throws the error the test resolver that cannot be created throws while it is created, when the running
	 * user is the user for whom it cannot be created.
	 *
	 * @throws UTIL_Exceptions.IllegalStateException When the running user is that user.
	 */
	private static void throwResolverCreationErrorForTheRefusingUser()
	{
		if(UserInfo.getUserId() == resolverRefusingUserId)
		{
			throw new UTIL_Exceptions.IllegalStateException(RESOLVER_CREATION_ERROR);
		}
	}

	/**
	 * @description A test type resolver. It counts the classes it is asked to find, throws a given error for a given class
	 * name, and hands every other name to the next resolver.
	 */
	private class RecordingResolver extends UTIL_TypeResolver.BaseClassResolver
	{
		/**
		 * @description How many times the resolver was asked to find a class.
		 */
		private Integer resolveCount = 0;

		/**
		 * @description The error to throw for each class name that should fail.
		 */
		private final Map<String, Exception> errorsByClassName = new Map<String, Exception>();

		/**
		 * @description The type to answer for each class name the resolver should find itself, as a resolver of your org
		 * finds a class in another namespace.
		 */
		private final Map<String, Type> typesByClassName = new Map<String, Type>();

		/**
		 * @description Counts the request, throws the error given for the name, answers the type given for the name, or asks
		 * the next resolver.
		 *
		 * @param className The name of the class to find.
		 *
		 * @return The type given for the name, the type the next resolver finds, or null.
		 */
		public override Type resolveType(String className)
		{
			resolveCount++;

			if(errorsByClassName.containsKey(className))
			{
				throw errorsByClassName.get(className);
			}

			if(typesByClassName.containsKey(className))
			{
				return typesByClassName.get(className);
			}

			return nextResolver?.resolveType(className);
		}
	}

	/**
	 * @description A test type resolver that throws while it is created, as a resolver class that does not compile would.
	 * It is public so that the package can find it by its name.
	 */
	public class UnbuildableResolver extends UTIL_TypeResolver.BaseClassResolver
	{
		{
			throwResolverCreationErrorForTheRefusingUser();
		}

		/**
		 * @description Never runs, because the resolver cannot be created.
		 *
		 * @param className The name of the class to find.
		 *
		 * @return Null.
		 */
		public override Type resolveType(String className)
		{
			return null;
		}
	}

	/**
	 * @description An abstract class that implements Schedulable. It cannot be created, but the check still answers that it
	 * is schedulable.
	 */
	@SuppressWarnings('PMD.KernUseSchedulerBase')
	public abstract class AbstractSchedulable implements Schedulable
	{
		/**
		 * @description A step that a concrete class would write.
		 */
		public abstract void prepare();
	}

	/**
	 * @description A Schedulable class that counts each instance created, so a test can prove that no instance is created.
	 */
	@SuppressWarnings('PMD.EmptyStatementBlock,PMD.KernUseSchedulerBase')
	public class CountedSchedulable implements Schedulable
	{
		{
			countedSchedulableInstances++;
		}

		/**
		 * @description Does nothing.
		 *
		 * @param context The SchedulableContext.
		 */
		public void execute(SchedulableContext context)
		{
		}
	}
}