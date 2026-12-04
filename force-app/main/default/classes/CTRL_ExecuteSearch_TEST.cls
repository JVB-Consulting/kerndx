// SPDX-License-Identifier: Apache-2.0
/**
 * @description Test Class for CTRL_ExecuteSearch
 *
 * @see CTRL_ExecuteSearch
 *
 * @author Jason van Beukering
 *
 * @group Selectors
 *
 * @date February 2026, December 2026
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest(seeAllData=false isParallel=false)
private class CTRL_ExecuteSearch_TEST
{
	/**
	 * @description Company name of the admin user created in the test setup. Each test finds that user by this name and
	 * runs as them.
	 */
	private static final String TEST_ADMIN_COMPANY = 'CTRL_ExecuteSearch_TEST-admin';
	/**
	 * @description Company name of the user who gets the search class from a permission set made in the test setup.
	 */
	private static final String CLASS_PERMISSION_SET_USER_COMPANY = 'CTRL_ExecuteSearch_TEST-class-permission-set';
	/**
	 * @description Company name of the user who gets the search class only from a permission set group made in the test
	 * setup.
	 */
	private static final String CLASS_PERMISSION_SET_GROUP_USER_COMPANY = 'CTRL_ExecuteSearch_TEST-class-group';
	/**
	 * @description Company name of the user who has no access to the search class and no Author Apex.
	 */
	private static final String NO_ACCESS_USER_COMPANY = 'CTRL_ExecuteSearch_TEST-no-access';
	/**
	 * @description Company name of the user who holds the package's Component Access permission set and nothing more.
	 */
	private static final String COMPONENT_ACCESS_USER_COMPANY = 'CTRL_ExecuteSearch_TEST-component-access';
	/**
	 * @description Company name of the user whose permission set holds Author Apex and gives no class.
	 */
	private static final String AUTHOR_APEX_USER_COMPANY = 'CTRL_ExecuteSearch_TEST-author-apex';
	/**
	 * @description Company name of the user who gets the search class from a session-based permission set that is
	 * assigned but not switched on.
	 */
	private static final String SESSION_PERMISSION_SET_USER_COMPANY = 'CTRL_ExecuteSearch_TEST-session-set';
	/**
	 * @description Company name of the user who gets this test class from a permission set, which gives access to its
	 * inner search class.
	 */
	private static final String OUTER_CLASS_USER_COMPANY = 'CTRL_ExecuteSearch_TEST-outer-class';
	/**
	 * @description Company name of the user on the Minimum Access - Salesforce profile who holds only the package's
	 * Component Access permission set. The profile gives no permission to view setup.
	 */
	private static final String MINIMUM_ACCESS_USER_COMPANY = 'CTRL_ExecuteSearch_TEST-minimum-access';
	/**
	 * @description Company name of the user who gets the search class only from a permission set group that must be
	 * switched on in a session. The group is assigned but not switched on.
	 */
	private static final String SESSION_GROUP_USER_COMPANY = 'CTRL_ExecuteSearch_TEST-session-group';
	/**
	 * @description The start of the name of each permission set made in the test setup. A random part follows it.
	 */
	private static final String PERMISSION_SET_NAME_PREFIX = 'ExecuteSearchTest';
	/**
	 * @description How many random letters and digits follow the start of a permission set name.
	 */
	private static final Integer PERMISSION_SET_NAME_RANDOM_LENGTH = 12;
	/**
	 * @description The field each search in these tests reads from the running user's own User record.
	 */
	private static final String SELECTED_FIELD = 'Id';
	/**
	 * @description The answer every search of the inner search class gives back.
	 */
	private static final String INNER_SEARCH_RESULT = 'Inner search ran';

	/**
	 * @description How many objects of the inner search class were created in the current test. Each new InnerSearch
	 * adds one. Apex allows no static variable in an inner class, so the count lives here.
	 */
	private static Integer innerSearchInstancesBuilt = 0;

	/**
	 * @description Creates a dedicated test admin user so System.runAs in each test starts a fresh
	 * permission-evaluation context, bypassing the synthetic-org permission-cache staleness issue
	 * that affected mutating the running user's permissionSet mid-transaction.
	 *
	 * It also creates one user for each way a user can have, or not have, access to a search class. Each user is on the
	 * Standard User profile, which gives no access to the package's search class and no Author Apex, except one user on
	 * the Minimum Access - Salesforce profile.
	 */
	@TestSetup
	private static void setupTestAdmin()
	{
		TST_Factory.newUserWithPermissionSet
				(
						SEL_Profile.PROFILE_SYSTEM_ADMIN,
						TEST_ADMIN_COMPANY,
						SEL_PermissionSet.ADMIN_PERMISSION_SET_API_NAME
				);

		// Salesforce sometimes refuses to save a permission set after a user was saved earlier in the same test. Inside
		// System.runAs it allows both, so the permission sets and the other users are created inside this block.
		System.runAs(getTestAdmin())
		{
			createSearchAccessUsers();
		}
	}

	/**
	 * @description Creates the users and permission sets that the search access tests run with:
	 * - a permission set that gives the package's search class, assigned to one user;
	 * - a permission set group that holds only that permission set, assigned to another user;
	 * - a user with no access;
	 * - a user with only the Component Access permission set;
	 * - a user on the Minimum Access - Salesforce profile with only the Component Access permission set;
	 * - a permission set that holds Author Apex and gives no class, assigned to one user;
	 * - a session-based permission set that gives the search class, assigned to one user and not switched on;
	 * - a session-based permission set group that holds the permission set giving the search class, assigned to one user
	 * and not switched on;
	 * - a permission set that gives this test class, assigned to one user.
	 */
	private static void createSearchAccessUsers()
	{
		SEL_ApexClass classSelector = new SEL_ApexClass();
		Id searchClassId = classSelector.findByQualifiedName(CTRL_Search.class.getName()).Id;
		Id testClassId = classSelector.findByQualifiedName(CTRL_ExecuteSearch_TEST.class.getName()).Id;

		PermissionSet classPermissionSet = (PermissionSet)buildPermissionSet().build();
		grantClass(classPermissionSet.Id, searchClassId);

		PermissionSetGroup classPermissionSetGroup = (PermissionSetGroup)TST_Builder.of(PermissionSetGroup.SObjectType).build();
		TST_Builder.of(PermissionSetGroupComponent.SObjectType)
				.withOverride(PermissionSetGroupComponent.PermissionSetGroupId, classPermissionSetGroup.Id)
				.withOverride(PermissionSetGroupComponent.PermissionSetId, classPermissionSet.Id)
				.build();
		Test.calculatePermissionSetGroup(classPermissionSetGroup.Id);

		PermissionSetGroup sessionPermissionSetGroup = (PermissionSetGroup)TST_Builder.of(PermissionSetGroup.SObjectType)
				.withOverride(PermissionSetGroup.HasActivationRequired, true)
				.build();
		TST_Builder.of(PermissionSetGroupComponent.SObjectType)
				.withOverride(PermissionSetGroupComponent.PermissionSetGroupId, sessionPermissionSetGroup.Id)
				.withOverride(PermissionSetGroupComponent.PermissionSetId, classPermissionSet.Id)
				.build();
		Test.calculatePermissionSetGroup(sessionPermissionSetGroup.Id);

		PermissionSet authorApexPermissionSet = (PermissionSet)buildPermissionSet()
				.withOverrides(new Map<SObjectField, Object>
				{
						PermissionSet.PermissionsAuthorApex => true,
						PermissionSet.PermissionsModifyMetadata => true,
						PermissionSet.PermissionsViewRoles => true,
						PermissionSet.PermissionsViewSetup => true
				})
				.build();

		PermissionSet sessionPermissionSet = (PermissionSet)buildPermissionSet().withOverride(PermissionSet.HasActivationRequired, true).build();
		grantClass(sessionPermissionSet.Id, searchClassId);

		PermissionSet outerClassPermissionSet = (PermissionSet)buildPermissionSet().build();
		grantClass(outerClassPermissionSet.Id, testClassId);

		TST_Factory.insertUser(SEL_Profile.PROFILE_STANDARD_USER, NO_ACCESS_USER_COMPANY);
		TST_Factory.newUserWithPermissionSet
				(
						SEL_Profile.PROFILE_STANDARD_USER,
						COMPONENT_ACCESS_USER_COMPANY,
						SEL_PermissionSet.COMPONENT_ACCESS_PERMISSION_SET_API_NAME
				);
		TST_Factory.newUserWithPermissionSet
				(
						SEL_Profile.PROFILE_MINIMUM_ACCESS,
						MINIMUM_ACCESS_USER_COMPANY,
						SEL_PermissionSet.COMPONENT_ACCESS_PERMISSION_SET_API_NAME
				);
		assignToNewUser(CLASS_PERMISSION_SET_USER_COMPANY, classPermissionSet.Id);
		assignToNewUser(CLASS_PERMISSION_SET_GROUP_USER_COMPANY, classPermissionSetGroup.Id);
		assignToNewUser(SESSION_GROUP_USER_COMPANY, sessionPermissionSetGroup.Id);
		assignToNewUser(AUTHOR_APEX_USER_COMPANY, authorApexPermissionSet.Id);
		assignToNewUser(SESSION_PERMISSION_SET_USER_COMPANY, sessionPermissionSet.Id);
		assignToNewUser(OUTER_CLASS_USER_COMPANY, outerClassPermissionSet.Id);
	}

	/**
	 * @description Will check that search is executed successfully
	 *
	 * @see CTRL_ExecuteSearch.executeSearchController
	 */
	@IsTest
	private static void executeSearchController()
	{
		System.runAs(getTestAdmin())
		{
			Foobar__c newFoobar = TST_Factory.insertFoobar();

			Map<String, Object> searchParameters = new Map<String, Object>
			{
					CTRL_Search.PARAMETER_RECORD_ID => newFoobar.Id,
					CTRL_Search.PARAMETER_SELECT_FIELDS => UTIL_Set.toList(UTIL_SObjectDescribe.getSObjectFieldNames(new Set<SObjectField>(new SEL_Foobar().fields)))
			};

			Test.startTest();

			Object result = CTRL_ExecuteSearch.executeSearchController(CTRL_Search.class.getName(), UTIL_String.EMPTY, searchParameters);

			Test.stopTest();

			Assert.isNotNull(result, 'Object not found');
			Assert.isInstanceOfType(result, Foobar__c.class, 'Incorrect Object Type Returned');
		}
	}

	/**
	 * @description Will check that search fails to not being provided with a controller name
	 *
	 * @see CTRL_ExecuteSearch.executeSearchController
	 */
	@IsTest
	private static void nullControllerName()
	{
		System.runAs(getTestAdmin())
		{
			assertExceptionThrown(null, IllegalArgumentException.class);
		}
	}

	/**
	 * @description Will check that call to controller fails correctly
	 *
	 * @param controllerName The name of the search controller class
	 * @param exceptionType The expected exception to be thrown
	 */
	private static void assertExceptionThrown(String controllerName, Type exceptionType)
	{
		Test.startTest();

		try
		{
			CTRL_ExecuteSearch.executeSearchController(controllerName, UTIL_String.EMPTY, null);
			Assert.fail('Expected Error to be thrown');
		}
		catch(Exception error)
		{
			Assert.isInstanceOfType(error, exceptionType, 'Incorrect exception thrown:' + error.getTypeName());
		}

		Test.stopTest();
	}

	/**
	 * @description Will check that search fails to not being provided with a controller name
	 *
	 * @see CTRL_ExecuteSearch.executeSearchController
	 */
	@IsTest
	private static void blankControllerName()
	{
		System.runAs(getTestAdmin())
		{
			assertExceptionThrown(UTIL_String.EMPTY, IllegalArgumentException.class);
		}
	}

	/**
	 * @description Will check that search fails to not being provided with a visible class name
	 *
	 * @see CTRL_ExecuteSearch.executeSearchController
	 */
	@IsTest
	private static void invalidControllerName()
	{
		System.runAs(getTestAdmin())
		{
			assertExceptionThrown(CTRL_ExecuteSearch_TEST.class.getName(), IllegalArgumentException.class);
		}
	}

	/**
	 * @description Will check that search fails to not being provided a class that supports the search interface
	 *
	 * @see CTRL_ExecuteSearch.executeSearchController
	 */
	@IsTest
	private static void interfaceNotSupported()
	{
		System.runAs(getTestAdmin())
		{
			assertExceptionThrown(CTRL_ExecuteSearch.class.getName(), TypeException.class);
		}
	}

	/**
	 * @description Proves that a user who gets the search class from a permission set can run it. The search reads the
	 * user's own User record, so the record that comes back shows that the search ran.
	 *
	 * @see CTRL_ExecuteSearch.executeSearchController
	 */
	@IsTest
	private static void shouldRunASearchClassTheUserHasThroughAPermissionSet()
	{
		User testUser = new SEL_User().findByCompanyName(CLASS_PERMISSION_SET_USER_COMPANY);

		System.runAs(testUser)
		{
			Test.startTest();

			Object result = runSearchForOwnUserRecord(CTRL_Search.class.getName());

			Test.stopTest();

			Assert.areEqual(testUser.Id, ((User)result).Id, 'Expected the search to run and return the user\'s own record');
		}
	}

	/**
	 * @description Proves that a user who gets the search class only from a permission set group can run it. A group
	 * assignment points at a permission set that holds everything the group gives.
	 *
	 * @see CTRL_ExecuteSearch.executeSearchController
	 */
	@IsTest
	private static void shouldRunASearchClassTheUserHasThroughAPermissionSetGroup()
	{
		User testUser = new SEL_User().findByCompanyName(CLASS_PERMISSION_SET_GROUP_USER_COMPANY);

		System.runAs(testUser)
		{
			Test.startTest();

			Object result = runSearchForOwnUserRecord(CTRL_Search.class.getName());

			Test.stopTest();

			Assert.areEqual(testUser.Id, ((User)result).Id, 'Expected the search to run for a user who has the class through a group');
		}
	}

	/**
	 * @description Proves that a user with no access to the search class and no Author Apex is refused. The error names
	 * the class. The class is never created: the count of InnerSearch objects stays at zero.
	 *
	 * @see CTRL_ExecuteSearch.executeSearchController
	 */
	@IsTest
	private static void shouldRefuseASearchClassTheUserCannotRun()
	{
		System.runAs(new SEL_User().findByCompanyName(NO_ACCESS_USER_COMPANY))
		{
			assertSearchRefused(InnerSearch.class.getName(), 'Expected the search to be refused for a user with no access to the class');
		}

		Assert.areEqual(0, innerSearchInstancesBuilt, 'Expected the refused search class never to be created');
	}

	/**
	 * @description Proves that a call is refused when the ApexClass table has no row for the search class, even for a
	 * user with Author Apex. The test administrator holds Author Apex, and the ApexClass read is made to find nothing.
	 *
	 * @see CTRL_ExecuteSearch.executeSearchController
	 */
	@IsTest
	private static void shouldRefuseWhenTheSearchClassHasNoClassRecord()
	{
		System.runAs(getTestAdmin())
		{
			TST_Mock.register(ApexClass.SObjectType, new List<SObject>());

			assertSearchRefused(CTRL_Search.class.getName(), 'Expected the search to be refused when the class has no row in the ApexClass table');
		}
	}

	/**
	 * @description Proves that a user who holds only the package's Component Access permission set can run the package's
	 * own search class, because that permission set gives it.
	 *
	 * @see CTRL_ExecuteSearch.executeSearchController
	 */
	@IsTest
	private static void shouldRunThePackageSearchClassForAComponentAccessUser()
	{
		User testUser = new SEL_User().findByCompanyName(COMPONENT_ACCESS_USER_COMPANY);

		System.runAs(testUser)
		{
			Test.startTest();

			Object result = runSearchForOwnUserRecord(CTRL_Search.class.getName());

			Test.stopTest();

			Assert.areEqual(testUser.Id, ((User)result).Id, 'Expected the search to run for a user with Component Access');
		}
	}

	/**
	 * @description Proves that a user on the Minimum Access - Salesforce profile who holds only the package's Component
	 * Access permission set can run the package's own search class. This user cannot read setup, and still gets the
	 * search.
	 *
	 * @see CTRL_ExecuteSearch.executeSearchController
	 */
	@IsTest
	private static void shouldRunThePackageSearchClassForAUserWhoCannotReadSetup()
	{
		User testUser = new SEL_User().findByCompanyName(MINIMUM_ACCESS_USER_COMPANY);

		System.runAs(testUser)
		{
			Test.startTest();

			Object result = runSearchForOwnUserRecord(CTRL_Search.class.getName());

			Test.stopTest();

			Assert.areEqual(testUser.Id, ((User)result).Id, 'Expected the search to run for a user who cannot read setup');
		}
	}

	/**
	 * @description Proves that a user whose permission set holds Author Apex can run the search class without a grant of
	 * the class. Salesforce treats Author Apex as access to every class.
	 *
	 * @see CTRL_ExecuteSearch.executeSearchController
	 */
	@IsTest
	private static void shouldRunASearchClassForAnAuthorApexUser()
	{
		User testUser = new SEL_User().findByCompanyName(AUTHOR_APEX_USER_COMPANY);

		System.runAs(testUser)
		{
			Test.startTest();

			Object result = runSearchForOwnUserRecord(CTRL_Search.class.getName());

			Test.stopTest();

			Assert.areEqual(testUser.Id, ((User)result).Id, 'Expected the search to run for a user with Author Apex');
		}
	}

	/**
	 * @description Proves that a user can run an inner search class when they have access to its outer class. Salesforce
	 * gives access to the outer class only, and an inner class goes with it.
	 *
	 * @see CTRL_ExecuteSearch.executeSearchController
	 */
	@IsTest
	private static void shouldRunAnInnerSearchClassThroughItsOuterClass()
	{
		System.runAs(new SEL_User().findByCompanyName(OUTER_CLASS_USER_COMPANY))
		{
			Test.startTest();

			Object result = CTRL_ExecuteSearch.executeSearchController(InnerSearch.class.getName(), UTIL_String.EMPTY, new Map<String, Object>());

			Test.stopTest();

			Assert.areEqual(INNER_SEARCH_RESULT, result, 'Expected the inner search class to run');
		}
	}

	/**
	 * @description Proves the order of the two lookups for a name in two parts, such as Outer.Inner. The controller first
	 * reads the name as a namespace and a class, and only when that finds nothing reads it as an outer class and an inner
	 * class.
	 *
	 * The test makes the first ApexClass read find nothing, and later reads find the real rows. The inner search class
	 * runs only when the outer class is looked up second. If the outer class were looked up first, that read would find
	 * nothing and the search would be refused.
	 *
	 * In an org with the package namespace, the inner class's name has three parts (namespace, outer class, inner
	 * class), so only one lookup runs. In that org the test leaves every read alone. It then proves only that the outer
	 * class is found under the namespace.
	 *
	 * @see CTRL_ExecuteSearch.executeSearchController
	 */
	@IsTest
	private static void shouldLookUpTheNamespacedClassBeforeTheOuterClass()
	{
		System.runAs(new SEL_User().findByCompanyName(OUTER_CLASS_USER_COMPANY))
		{
			if(String.isBlank(UTIL_System.getManagedPackageNamespace()))
			{
				TST_Mock.registerNext(ApexClass.SObjectType, new List<SObject>());
			}

			Test.startTest();

			Object result = CTRL_ExecuteSearch.executeSearchController(InnerSearch.class.getName(), UTIL_String.EMPTY, new Map<String, Object>());

			Test.stopTest();

			Assert.areEqual(INNER_SEARCH_RESULT, result, 'Expected the inner search class to run through its outer class');
		}
	}

	/**
	 * @description Proves that a permission set that must be switched on in a session never counts, even when it gives
	 * the class. The set is assigned but not switched on, and the user is refused.
	 *
	 * @see CTRL_ExecuteSearch.executeSearchController
	 */
	@IsTest
	private static void shouldRefuseASearchClassGrantedOnlyByASessionSet()
	{
		System.runAs(new SEL_User().findByCompanyName(SESSION_PERMISSION_SET_USER_COMPANY))
		{
			assertSearchRefused(CTRL_Search.class.getName(), 'Expected the search to be refused, because a permission set that must be switched on in a session never counts');
		}
	}

	/**
	 * @description Proves that a permission set group that must be switched on in a session never counts, even when it
	 * holds a permission set that gives the class. The group is assigned but not switched on, and the user is refused.
	 *
	 * @see CTRL_ExecuteSearch.executeSearchController
	 */
	@IsTest
	private static void shouldRefuseASearchClassGrantedOnlyByASessionGroup()
	{
		System.runAs(new SEL_User().findByCompanyName(SESSION_GROUP_USER_COMPANY))
		{
			assertSearchRefused(CTRL_Search.class.getName(), 'Expected the search to be refused, because a group that must be switched on in a session never counts');
		}
	}

	/**
	 * @description Runs a search class as the running user and checks that it is refused: the call throws an error the
	 * page can show, and its message is the refusal message that names the class. A refused call gives back nothing, so
	 * the search did not run.
	 *
	 * @param searchClassName The name of the search class to run.
	 * @param failureMessage The message to show when the search is not refused.
	 */
	private static void assertSearchRefused(String searchClassName, String failureMessage)
	{
		Test.startTest();

		try
		{
			runSearchForOwnUserRecord(searchClassName);
			Assert.fail(failureMessage);
		}
		catch(Exception error)
		{
			Assert.isInstanceOfType(error, AuraHandledException.class, 'Expected an error the page can show, but got: ' + error.getTypeName());
			Assert.areEqual(getRefusalMessage(searchClassName), error.getMessage(), 'Expected the message to name the class');
		}

		Test.stopTest();
	}

	/**
	 * @description Retrieves the committed test admin user set up in @TestSetup for use with
	 * System.runAs, so each test body runs with a fresh permission-evaluation context.
	 *
	 * @return The test admin User record.
	 */
	private static User getTestAdmin()
	{
		return new SEL_User().findByCompanyName(TEST_ADMIN_COMPANY);
	}

	/**
	 * @description Runs a search class through the controller and asks it to read the running user's own User record.
	 * Every user may read their own record, so the search finds it whenever it runs.
	 *
	 * @param searchClassName The name of the search class to run.
	 *
	 * @return What the search gave back.
	 */
	private static Object runSearchForOwnUserRecord(String searchClassName)
	{
		Map<String, Object> searchParameters = new Map<String, Object>
		{
				CTRL_Search.PARAMETER_RECORD_ID => UserInfo.getUserId(),
				CTRL_Search.PARAMETER_SELECT_FIELDS => new List<String> {SELECTED_FIELD}
		};

		return CTRL_ExecuteSearch.executeSearchController(searchClassName, UTIL_String.EMPTY, searchParameters);
	}

	/**
	 * @description Gives the message the controller shows when it refuses a search class.
	 *
	 * @param searchClassName The name of the refused class.
	 *
	 * @return The message with the class name filled in.
	 */
	private static String getRefusalMessage(String searchClassName)
	{
		return String.format(System.Label.ExecuteSearch_NoAccessToSearchClass, new List<String> {searchClassName});
	}

	/**
	 * @description Starts a new permission set with a random name. The caller sets any permission it needs and saves it.
	 *
	 * @return The builder of the permission set.
	 */
	private static TST_Builder.Builder buildPermissionSet()
	{
		String permissionSetName = PERMISSION_SET_NAME_PREFIX + UTIL_Random.randomAlphanumeric(PERMISSION_SET_NAME_RANDOM_LENGTH);

		return TST_Builder.of(PermissionSet.SObjectType)
				.withOptionalFields(new List<String>(UTIL_SObjectDescribe.getDescribe(PermissionSet.SObjectType).getCreatableRequiredFields()))
				.withOverride(PermissionSet.Name, permissionSetName)
				.withOverride(PermissionSet.Label, permissionSetName);
	}

	/**
	 * @description Gives an Apex class to a permission set.
	 *
	 * @param permissionSetId The permission set that gets the class.
	 * @param classId The Id of the class in the ApexClass table.
	 */
	private static void grantClass(Id permissionSetId, Id classId)
	{
		TST_Builder.of(SetupEntityAccess.SObjectType)
				.withOverride(SetupEntityAccess.ParentId, permissionSetId)
				.withOverride(SetupEntityAccess.SetupEntityId, classId)
				.build();
	}

	/**
	 * @description Saves a new user on the Standard User profile and assigns a permission set or a permission set group
	 * to them.
	 *
	 * @param companyName The company name that the tests find the user by.
	 * @param permissionSetOrGroupId The permission set or permission set group to assign.
	 */
	private static void assignToNewUser(String companyName, Id permissionSetOrGroupId)
	{
		User newUser = TST_Factory.insertUser(SEL_Profile.PROFILE_STANDARD_USER, companyName);
		TST_Factory.createPermissionSetAssignments(new List<User> {newUser}, permissionSetOrGroupId);
	}

	/**
	 * @description A search class inside this test class. Access to it comes from access to this test class, its outer
	 * class. It gives back a fixed answer, so a test can see that it ran. It counts how many objects of it were created,
	 * so a test can see that a refused class was never created.
	 */
	public class InnerSearch implements IF_Search
	{
		{
			innerSearchInstancesBuilt++;
		}

		/**
		 * @description Gives back a fixed answer and ignores what it is given.
		 *
		 * @param searchTerm Not used.
		 * @param searchParameters Not used.
		 *
		 * @return The fixed answer, INNER_SEARCH_RESULT.
		 */
		public Object search(Object searchTerm, Map<String, Object> searchParameters)
		{
			return INNER_SEARCH_RESULT;
		}
	}
}