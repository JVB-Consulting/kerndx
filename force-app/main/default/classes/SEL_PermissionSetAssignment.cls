// SPDX-License-Identifier: Apache-2.0
/**
 * @description Selector for the PermissionSetAssignment SObject. Provides methods for checking
 * permission set and permission set group assignments for users.
 *
 * @see SEL_Base
 * @see SEL_PermissionSetAssignment_TEST
 *
 * @author Jason van Beukering
 *
 * @group Selectors
 *
 * @date February 2026, December 2026
 */
public inherited sharing class SEL_PermissionSetAssignment extends SEL_Base
{
	/**
	 * @description The Permission Set (or Group) name relationship path.
	 */
	public static final String FIELD_PERMISSION_SET_NAME = 'PermissionSet.Name';

	/**
	 * @description The API name of the user assigned the permission set.
	 */
	public static final String FIELD_ASSIGNEE_ID = PermissionSetAssignment.AssigneeId.getDescribe().name;

	/**
	 * @description The API name of the assigned permission set.
	 */
	public static final String FIELD_PERMISSION_SET_ID = PermissionSetAssignment.PermissionSetId.getDescribe().name;

	/**
	 * @description The path from a permission set assignment to the Author Apex permission of its permission set. Salesforce
	 * treats a user with Author Apex as a user with access to every Apex class.
	 */
	private static final String FIELD_PERMISSION_SET_AUTHOR_APEX = 'PermissionSet.PermissionsAuthorApex';

	/**
	 * @description The path from a permission set assignment to the flag that says its permission set must be switched on
	 * in a session. Such a permission set never counts toward access to an Apex class.
	 */
	private static final String FIELD_PERMISSION_SET_ACTIVATION_REQUIRED = 'PermissionSet.HasActivationRequired';

	/**
	 * @description Constructs a PermissionSetAssignment selector with the PermissionSetAssignment SObjectType.
	 */
	public SEL_PermissionSetAssignment()
	{
		super(PermissionSetAssignment.SObjectType);
	}

	/**
	 * @description Returns an empty list as this selector uses count queries and specific field selections.
	 *
	 * @return Empty list of SObjectField tokens
	 */
	public override List<SObjectField> getFields()
	{
		return new List<SObjectField>();
	}

	/**
	 * @description Returns relationship field paths for PermissionSetAssignment queries.
	 *
	 * @return List of field path strings including the permission set name relationship
	 */
	public override List<String> getFieldPaths()
	{
		return new List<String> {FIELD_PERMISSION_SET_NAME};
	}

	/**
	 * @description Framework-internal schema selector — always runs in `AccessLevel.SYSTEM_MODE`
	 * regardless of the `UserModeQueries_Enabled` feature flag. Running users can typically only
	 * see their own PermissionSetAssignment records, but framework permission-check machinery
	 * often needs to evaluate assignments for OTHER users (context user lookups, batch processing),
	 * so USER_MODE reads would return scoped-out results and the check would silently fail.
	 *
	 * @return `true` — this selector requires SYSTEM_MODE.
	 */
	public override Boolean systemModeRequired()
	{
		return true;
	}

	/**
	 * @description Checks if the running user has a permission set or permission set group assigned.
	 *
	 * @param permissionSetName The API name of the permission set or group
	 *
	 * @return True if assigned to the running user
	 *
	 * @example
	 * ```apex
	 * Boolean isAssigned = new SEL_PermissionSetAssignment().isAssigned('My_Permission_Set');
	 * ```
	 */
	public Boolean isAssigned(String permissionSetName)
	{
		return isAssigned(permissionSetName, UserInfo.getUserId());
	}

	/**
	 * @description Checks if a specific user has a permission set or permission set group assigned.
	 *
	 * @param permissionSetName The API name of the permission set or group
	 * @param userId The user to check
	 *
	 * @return True if the user has the permission set assigned
	 *
	 * @example
	 * ```apex
	 * Boolean isAssigned = new SEL_PermissionSetAssignment().isAssigned('My_Permission_Set', someUserId);
	 * ```
	 */
	public Boolean isAssigned(String permissionSetName, Id userId)
	{
		Boolean isAssigned = String.isNotBlank(permissionSetName) && String.isNotBlank(userId);

		if(isAssigned)
		{
			isAssigned = query
					.condition(PermissionSetAssignment.AssigneeId).equals(userId)
					.condition(FIELD_PERMISSION_SET_NAME).equals(permissionSetName)
					.count() > 0;
		}

		return isAssigned;
	}

	/**
	 * @description Checks whether ANY user holds the named permission set — an org-configuration
	 * existence probe (is the capability granted to someone at all), deliberately not scoped to the
	 * running user: a health check must not warn for a correctly configured org just because the
	 * viewer is not a grantee.
	 *
	 * @param permissionSetName The API name of the permission set or group
	 *
	 * @return True when at least one assignment exists
	 *
	 * @example
	 * ```apex
	 * Boolean granted = new SEL_PermissionSetAssignment().hasAnyAssignee('AsyncChainAbort');
	 * ```
	 */
	public Boolean hasAnyAssignee(String permissionSetName)
	{
		return String.isNotBlank(permissionSetName) && query.condition(FIELD_PERMISSION_SET_NAME).equals(permissionSetName).count() > 0;
	}

	/**
	 * @description Checks if a user has ANY of the specified permission sets assigned.
	 *
	 * @param userId The user to check
	 * @param permissionSetIds Set of PermissionSet IDs to check against
	 *
	 * @return True if the user has at least one of the permission sets assigned
	 *
	 * @example
	 * ```apex
	 * Boolean hasAny = new SEL_PermissionSetAssignment().hasAnyAssignment(someUserId, permSetIds);
	 * ```
	 */
	public Boolean hasAnyAssignment(Id userId, Set<Id> permissionSetIds)
	{
		if(String.isBlank(userId) || permissionSetIds == null || permissionSetIds.isEmpty())
		{
			return false;
		}

		return query
				.condition(PermissionSetAssignment.AssigneeId).equals(userId)
				.condition(PermissionSetAssignment.PermissionSetId).isIn(new List<Id>(permissionSetIds))
				.count() > 0;
	}

	/**
	 * @description Checks whether a user has a permission set assignment that gives an Apex class. A profile counts,
	 * because each profile has a permission set of its own. A permission set group counts too, because a group assignment
	 * points at a permission set that holds everything the group gives.
	 *
	 * Only assignments that are in effect count. See hasAssignmentInEffect for which assignments those are.
	 *
	 * @param userId The user to check. When it is null, the answer is false and nothing is read.
	 * @param apexClassId The Id of the class in the ApexClass table. When it is null, the answer is false and nothing is
	 * read.
	 *
	 * @return True when one of the user's assignments in effect gives the class.
	 *
	 * @example
	 * ```apex
	 * Boolean isGranted = new SEL_PermissionSetAssignment().isClassGranted(UserInfo.getUserId(), classRow.Id);
	 * ```
	 */
	public Boolean isClassGranted(Id userId, Id apexClassId)
	{
		if(String.isBlank(userId) || String.isBlank(apexClassId))
		{
			return false;
		}

		QRY_Builder.Builder permissionSetsGivingClass = QRY_Builder.selectFrom(SetupEntityAccess.SObjectType)
				.systemModeInternal()
				.fields(new List<SObjectField> {SetupEntityAccess.ParentId})
				.condition(SetupEntityAccess.SetupEntityId).equals(apexClassId);

		return hasAssignmentInEffect(userId, query.condition(PermissionSetAssignment.PermissionSetId).isIn(permissionSetsGivingClass));
	}

	/**
	 * @description Checks whether a user has a permission set assignment that holds Author Apex. Salesforce treats a user
	 * with Author Apex as a user with access to every Apex class.
	 *
	 * Only assignments that are in effect count. See hasAssignmentInEffect for which assignments those are.
	 *
	 * @param userId The user to check. When it is null, the answer is false and nothing is read.
	 *
	 * @return True when one of the user's assignments in effect holds Author Apex.
	 *
	 * @example
	 * ```apex
	 * Boolean canWriteApex = new SEL_PermissionSetAssignment().hasAuthorApex(UserInfo.getUserId());
	 * ```
	 */
	public Boolean hasAuthorApex(Id userId)
	{
		if(String.isBlank(userId))
		{
			return false;
		}

		return hasAssignmentInEffect(userId, query.condition(FIELD_PERMISSION_SET_AUTHOR_APEX).equals(true));
	}

	/**
	 * @description Checks whether a user has at least one permission set assignment in effect that matches a query.
	 * Salesforce does not allow a sub-query inside an OR, so a class grant and Author Apex are checked by two reads.
	 *
	 * An assignment is in effect when Salesforce marks it active and its permission set does not need to be switched on
	 * in a session. A permission set that must be switched on in a session never counts, whether it is switched on or
	 * not.
	 *
	 * The same holds for a permission set group that must be switched on in a session. Its assignment points at a
	 * permission set that Salesforce marks the same way.
	 *
	 * The read skips the running user's object and field permissions and record sharing, so the answer does not depend
	 * on what the user may read. It saves nothing.
	 *
	 * @param userId The user to check.
	 * @param assignments A query on PermissionSetAssignment that already holds its own condition.
	 *
	 * @return True when such an assignment exists.
	 */
	private static Boolean hasAssignmentInEffect(Id userId, QRY_Builder.Builder assignments)
	{
		return assignments
				.condition(PermissionSetAssignment.AssigneeId).equals(userId)
				.condition(PermissionSetAssignment.IsActive).equals(true)
				.condition(FIELD_PERMISSION_SET_ACTIVATION_REQUIRED).equals(false)
				.systemModeInternal()
				.bypassSharingInternal()
				.exists();
	}
}