// SPDX-License-Identifier: Apache-2.0
/**
 * @description Unit tests for SEL_PermissionSetAssignment selector.
 *
 * @see SEL_PermissionSetAssignment
 *
 * @author Jason van Beukering
 *
 * @group Selectors
 *
 * @date February 2026, December 2026
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest(seeAllData=false)
private class SEL_PermissionSetAssignment_TEST
{
	/**
	 * @description Unique Federation Identifier used to locate the test user across test methods.
	 */
	private static final String TEST_FEDERATION_ID = '9a5e78d1-2c3f-4b8a-9d6e-7f1a2b3c4d5e';

	/**
	 * @description The start of the name of each permission set a test saves. A random part follows it.
	 */
	private static final String PERMISSION_SET_NAME_PREFIX = 'AssignmentSelectorTest';

	/**
	 * @description How many random letters and digits follow the start of a permission set name.
	 */
	private static final Integer PERMISSION_SET_NAME_RANDOM_LENGTH = 12;

	/**
	 * @description Sets up a standard user with a known FederationIdentifier for use in all tests.
	 */
	@TestSetup
	private static void setup()
	{
		User newUser = TST_Factory.newUser(SEL_Profile.PROFILE_STANDARD_USER);
		newUser.FederationIdentifier = TEST_FEDERATION_ID;
		insert newUser;

		TST_Factory.createPermissionSetAssignments(new List<User> {newUser}, SEL_PermissionSet.ADMIN_PERMISSION_SET_API_NAME);
	}

	/**
	 * @description Tests that isAssigned(name) returns true for the running user with an assigned permission set.
	 */
	@IsTest
	private static void isAssignedForRunningUserReturnsTrue()
	{
		User testUser = new SEL_User().findByFederationId(TEST_FEDERATION_ID);

		System.runAs(testUser)
		{
			Test.startTest();

			Boolean isAssigned = new SEL_PermissionSetAssignment().isAssigned(SEL_PermissionSet.ADMIN_PERMISSION_SET_API_NAME);

			Test.stopTest();

			Assert.isTrue(isAssigned, 'Permission set should be assigned to running user');
		}
	}

	/**
	 * @description Tests that isAssigned(name) returns false for a non-existent permission set.
	 */
	@IsTest
	private static void isAssignedForRunningUserReturnsFalseForNonExistent()
	{
		User testUser = new SEL_User().findByFederationId(TEST_FEDERATION_ID);

		System.runAs(testUser)
		{
			Test.startTest();

			Boolean isAssigned = new SEL_PermissionSetAssignment().isAssigned('NonExistent_Permission_Set');

			Test.stopTest();

			Assert.isFalse(isAssigned, 'Non-existent permission set should not be assigned');
		}
	}

	/**
	 * @description Tests that isAssigned(name) returns false for blank permission set name.
	 */
	@IsTest
	private static void isAssignedForRunningUserReturnsFalseForBlank()
	{
		Test.startTest();

		Boolean isAssigned = new SEL_PermissionSetAssignment().isAssigned('');

		Test.stopTest();

		Assert.isFalse(isAssigned, 'Blank permission set name should return false');
	}

	/**
	 * @description Tests that isAssigned(name, userId) returns true for a user with an assigned permission set.
	 */
	@IsTest
	private static void isAssignedForSpecificUserReturnsTrue()
	{
		User testUser = new SEL_User().findByFederationId(TEST_FEDERATION_ID);

		Test.startTest();

		Boolean isAssigned = new SEL_PermissionSetAssignment().isAssigned(SEL_PermissionSet.ADMIN_PERMISSION_SET_API_NAME, testUser.Id);

		Test.stopTest();

		Assert.isTrue(isAssigned, 'Permission set should be assigned to specified user');
	}

	/**
	 * @description Tests that isAssigned(name, userId) returns false for a user without the permission set.
	 */
	@IsTest
	private static void isAssignedForSpecificUserReturnsFalseForNonAssigned()
	{
		User testUser = new SEL_User().findByFederationId(TEST_FEDERATION_ID);

		Test.startTest();

		Boolean isAssigned = new SEL_PermissionSetAssignment().isAssigned(SEL_PermissionSet.READ_ONLY_PERMISSION_SET_API_NAME, testUser.Id);

		Test.stopTest();

		Assert.isFalse(isAssigned, 'Unassigned permission set should return false');
	}

	/**
	 * @description Tests that isAssigned(name, userId) returns false for blank user ID.
	 */
	@IsTest
	private static void isAssignedForSpecificUserReturnsFalseForBlankUserId()
	{
		Test.startTest();

		Boolean isAssigned = new SEL_PermissionSetAssignment().isAssigned(SEL_PermissionSet.ADMIN_PERMISSION_SET_API_NAME, null);

		Test.stopTest();

		Assert.isFalse(isAssigned, 'Null user ID should return false');
	}

	/**
	 * @description Tests that hasAnyAssignment returns true when user has one of the permission sets.
	 */
	@IsTest
	private static void hasAnyAssignmentReturnsTrueWhenAssigned()
	{
		User testUser = new SEL_User().findByFederationId(TEST_FEDERATION_ID);
		PermissionSet adminPermSet =
		[
				SELECT Id
				FROM PermissionSet
				WHERE Name = :SEL_PermissionSet.ADMIN_PERMISSION_SET_API_NAME
				LIMIT 1
		];
		PermissionSet readOnlyPermSet =
		[
				SELECT Id
				FROM PermissionSet
				WHERE Name = :SEL_PermissionSet.READ_ONLY_PERMISSION_SET_API_NAME
				LIMIT 1
		];

		Set<Id> permissionSetIds = new Set<Id> {adminPermSet.Id, readOnlyPermSet.Id};

		Test.startTest();

		Boolean hasAny = new SEL_PermissionSetAssignment().hasAnyAssignment(testUser.Id, permissionSetIds);

		Test.stopTest();

		Assert.isTrue(hasAny, 'User should have at least one of the permission sets');
	}

	/**
	 * @description Tests that hasAnyAssignment returns false when user has none of the permission sets.
	 */
	@IsTest
	private static void hasAnyAssignmentReturnsFalseWhenNotAssigned()
	{
		User testUser = new SEL_User().findByFederationId(TEST_FEDERATION_ID);
		PermissionSet readOnlyPermSet = new SEL_PermissionSet().findByName(SEL_PermissionSet.READ_ONLY_PERMISSION_SET_API_NAME);

		Set<Id> permissionSetIds = new Set<Id> {readOnlyPermSet.Id};

		Test.startTest();

		Boolean hasAny = new SEL_PermissionSetAssignment().hasAnyAssignment(testUser.Id, permissionSetIds);

		Test.stopTest();

		Assert.isFalse(hasAny, 'User should not have any of the permission sets');
	}

	/**
	 * @description Tests that hasAnyAssignment returns false for null user ID.
	 */
	@IsTest
	private static void hasAnyAssignmentReturnsFalseForNullUserId()
	{
		Test.startTest();

		Boolean hasAny = new SEL_PermissionSetAssignment().hasAnyAssignment(null, new Set<Id> {UserInfo.getUserId()});

		Test.stopTest();

		Assert.isFalse(hasAny, 'Null user ID should return false');
	}

	/**
	 * @description Tests that hasAnyAssignment returns false for empty permission set IDs.
	 */
	@IsTest
	private static void hasAnyAssignmentReturnsFalseForEmptySet()
	{
		Test.startTest();

		Boolean hasAny = new SEL_PermissionSetAssignment().hasAnyAssignment(UserInfo.getUserId(), new Set<Id>());

		Test.stopTest();

		Assert.isFalse(hasAny, 'Empty permission set IDs should return false');
	}

	/**
	 * @description Tests that hasAnyAssignee reports true for a set someone holds, false for a set nobody holds, and false for a blank name.
	 */
	@IsTest
	private static void shouldReportAnyAssigneeForAssignedSet()
	{
		Assert.isTrue(new SEL_PermissionSetAssignment().hasAnyAssignee(SEL_PermissionSet.ADMIN_PERMISSION_SET_API_NAME), 'Admin set has an assignee in the test context');
		Assert.isFalse(new SEL_PermissionSetAssignment().hasAnyAssignee('NoSuchPermissionSetName'), 'A set nobody holds reports no assignees');
		Assert.isFalse(new SEL_PermissionSetAssignment().hasAnyAssignee(null), 'A blank name reports no assignees');
	}

	/**
	 * @description Proves that isClassGranted finds a class that a permission set assigned to the user gives.
	 */
	@IsTest
	private static void shouldFindAClassGrantedToTheUser()
	{
		Id classId = getThisTestClassId();
		Id userId = assignToNewUser(buildPermissionSetGivingClass(classId, false));

		Test.startTest();

		Boolean isGranted = new SEL_PermissionSetAssignment().isClassGranted(userId, classId);

		Test.stopTest();

		Assert.isTrue(isGranted, 'Expected the class to be granted through the assigned permission set');
	}

	/**
	 * @description Proves that isClassGranted finds no grant for a user whose permission sets do not give the class.
	 */
	@IsTest
	private static void shouldNotFindAClassTheUserIsNotGranted()
	{
		Id userId = TST_Factory.insertUser(SEL_Profile.PROFILE_STANDARD_USER).Id;

		Test.startTest();

		Boolean isGranted = new SEL_PermissionSetAssignment().isClassGranted(userId, getThisTestClassId());

		Test.stopTest();

		Assert.isFalse(isGranted, 'Expected no grant for a user whose permission sets do not give the class');
	}

	/**
	 * @description Proves that isClassGranted leaves out a permission set that must be switched on in a session. Such a
	 * set never counts, even when it gives the class and is assigned.
	 */
	@IsTest
	private static void shouldLeaveOutASessionSetWhenCheckingAClassGrant()
	{
		Id classId = getThisTestClassId();
		Id userId = assignToNewUser(buildPermissionSetGivingClass(classId, true));

		Test.startTest();

		Boolean isGranted = new SEL_PermissionSetAssignment().isClassGranted(userId, classId);

		Test.stopTest();

		Assert.isFalse(isGranted, 'Expected a permission set that must be switched on in a session never to count');
	}

	/**
	 * @description Proves that hasAuthorApex finds Author Apex in a permission set assigned to the user.
	 */
	@IsTest
	private static void shouldFindAuthorApexHeldByTheUser()
	{
		Id userId = assignToNewUser(buildAuthorApexPermissionSet(false));

		Test.startTest();

		Boolean hasAuthorApex = new SEL_PermissionSetAssignment().hasAuthorApex(userId);

		Test.stopTest();

		Assert.isTrue(hasAuthorApex, 'Expected Author Apex through the assigned permission set');
	}

	/**
	 * @description Proves that hasAuthorApex finds nothing for a Standard User with no other permission set. That profile
	 * does not hold Author Apex.
	 */
	@IsTest
	private static void shouldNotFindAuthorApexForAUserWithoutIt()
	{
		Id userId = TST_Factory.insertUser(SEL_Profile.PROFILE_STANDARD_USER).Id;

		Test.startTest();

		Boolean hasAuthorApex = new SEL_PermissionSetAssignment().hasAuthorApex(userId);

		Test.stopTest();

		Assert.isFalse(hasAuthorApex, 'Expected no Author Apex for a Standard User with no other permission set');
	}

	/**
	 * @description Proves that hasAuthorApex leaves out a permission set that must be switched on in a session. Such a set
	 * never counts, even when it holds Author Apex and is assigned.
	 */
	@IsTest
	private static void shouldLeaveOutASessionSetWhenCheckingAuthorApex()
	{
		Id userId = assignToNewUser(buildAuthorApexPermissionSet(true));

		Test.startTest();

		Boolean hasAuthorApex = new SEL_PermissionSetAssignment().hasAuthorApex(userId);

		Test.stopTest();

		Assert.isFalse(hasAuthorApex, 'Expected a permission set that must be switched on in a session never to count');
	}

	/**
	 * @description Proves that isClassGranted answers false for a null class Id and for a null user Id, and reads nothing.
	 */
	@IsTest
	private static void shouldNotFindAClassGrantForANullClassIdOrANullUserId()
	{
		Id userId = new SEL_User().findByFederationId(TEST_FEDERATION_ID).Id;
		Id classId = getThisTestClassId();

		Test.startTest();

		Boolean isGrantedForNullClass = new SEL_PermissionSetAssignment().isClassGranted(userId, null);
		Boolean isGrantedForNullUser = new SEL_PermissionSetAssignment().isClassGranted(null, classId);
		Integer queriesUsed = UTIL_Limits.soqlQueries().used();

		Test.stopTest();

		Assert.isFalse(isGrantedForNullClass, 'Expected no grant for a null class Id');
		Assert.isFalse(isGrantedForNullUser, 'Expected no grant for a null user Id');
		Assert.areEqual(0, queriesUsed, 'Expected nothing to be read for a null class Id or a null user Id');
	}

	/**
	 * @description Proves that hasAuthorApex answers false for a null user Id and reads nothing.
	 */
	@IsTest
	private static void shouldNotFindAuthorApexForANullUserId()
	{
		Test.startTest();

		Boolean hasAuthorApex = new SEL_PermissionSetAssignment().hasAuthorApex(null);
		Integer queriesUsed = UTIL_Limits.soqlQueries().used();

		Test.stopTest();

		Assert.isFalse(hasAuthorApex, 'Expected no Author Apex for a null user Id');
		Assert.areEqual(0, queriesUsed, 'Expected nothing to be read for a null user Id');
	}

	/**
	 * @description Gives the Id of this test class in the ApexClass table.
	 *
	 * @return The Id of the class row.
	 */
	private static Id getThisTestClassId()
	{
		return new SEL_ApexClass().findByQualifiedName(SEL_PermissionSetAssignment_TEST.class.getName()).Id;
	}

	/**
	 * @description Saves a new permission set that gives an Apex class.
	 *
	 * @param classId The Id of the class in the ApexClass table.
	 * @param isSessionBased True when the permission set must be switched on in a session.
	 *
	 * @return The Id of the new permission set.
	 */
	private static Id buildPermissionSetGivingClass(Id classId, Boolean isSessionBased)
	{
		Id permissionSetId = buildPermissionSet(new Map<SObjectField, Object> {PermissionSet.HasActivationRequired => isSessionBased});

		TST_Builder.of(SetupEntityAccess.SObjectType)
				.withOverride(SetupEntityAccess.ParentId, permissionSetId)
				.withOverride(SetupEntityAccess.SetupEntityId, classId)
				.build();

		return permissionSetId;
	}

	/**
	 * @description Saves a new permission set that holds Author Apex. Salesforce needs three other permissions turned on
	 * with Author Apex, so they are turned on too.
	 *
	 * @param isSessionBased True when the permission set must be switched on in a session.
	 *
	 * @return The Id of the new permission set.
	 */
	private static Id buildAuthorApexPermissionSet(Boolean isSessionBased)
	{
		return buildPermissionSet(new Map<SObjectField, Object>
		{
				PermissionSet.HasActivationRequired => isSessionBased,
				PermissionSet.PermissionsAuthorApex => true,
				PermissionSet.PermissionsModifyMetadata => true,
				PermissionSet.PermissionsViewRoles => true,
				PermissionSet.PermissionsViewSetup => true
		});
	}

	/**
	 * @description Saves a new permission set with a random name and the given field values.
	 *
	 * @param fieldValues The field values to set on the permission set.
	 *
	 * @return The Id of the new permission set.
	 */
	private static Id buildPermissionSet(Map<SObjectField, Object> fieldValues)
	{
		String permissionSetName = PERMISSION_SET_NAME_PREFIX + UTIL_Random.randomAlphanumeric(PERMISSION_SET_NAME_RANDOM_LENGTH);
		Map<SObjectField, Object> valuesWithName = new Map<SObjectField, Object>(fieldValues);
		valuesWithName.put(PermissionSet.Name, permissionSetName);
		valuesWithName.put(PermissionSet.Label, permissionSetName);
		List<String> requiredFieldNames = new List<String>(UTIL_SObjectDescribe.getDescribe(PermissionSet.SObjectType).getCreatableRequiredFields());

		return TST_Builder.of(PermissionSet.SObjectType).withOverrides(valuesWithName).withOptionalFields(requiredFieldNames).build().Id;
	}

	/**
	 * @description Saves a new user on the Standard User profile and assigns a permission set to them.
	 *
	 * @param permissionSetId The permission set to assign.
	 *
	 * @return The Id of the new user.
	 */
	private static Id assignToNewUser(Id permissionSetId)
	{
		User newUser = TST_Factory.insertUser(SEL_Profile.PROFILE_STANDARD_USER);
		TST_Factory.createPermissionSetAssignments(new List<User> {newUser}, permissionSetId);
		return newUser.Id;
	}
}