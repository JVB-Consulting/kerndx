// SPDX-License-Identifier: Apache-2.0
/**
 * @description Controller class responsible for managing the instantiation of a search interface and
 * executing the associated search method. Provides flexibility by dynamically instantiating
 * the controller based on the provided class name, which must support the `IF_Search` interface.
 *
 * The class name comes from the browser, so it is not trusted. Before the class is created, the controller checks that
 * the running user has access to that Apex class, the way Salesforce gives access to a class.
 *
 * @see CTRL_ExecuteSearch_TEST
 * @see IF_Search
 *
 * @author Jason van Beukering
 *
 * @group Selectors
 *
 * @date February 2026, December 2026
 */
public inherited sharing class CTRL_ExecuteSearch
{
	/**
	 * @description Dynamically creates an instance of the specified search controller and executes the search
	 * operation with the provided search term and parameters.
	 * This method utilizes reflection to instantiate the controller based on the `controllerName`,
	 * which must implement the `IF_Search` interface. The search term and parameters are then passed
	 * to the search method of the instantiated controller to retrieve relevant results.
	 *
	 * The class is created only when the running user has access to it. See hasClassAccess for how access is checked.
	 *
	 * @param controllerName The fully qualified class name of the search controller to instantiate, such as "AccountSearchController".
	 * Must be a valid class name implementing the `IF_Search` interface.
	 * @param searchTerm The search term or criteria for executing the search. The search term is passed as an Object
	 * to support various data types, based on the needs of the specific search implementation.
	 * @param searchParameters A map of search parameters, with each key-value pair representing additional criteria
	 * or filters that can be applied during the search. The map allows for flexible, dynamic search functionality.
	 *
	 * @return The search results as an Object. The structure of the returned data depends on the specific implementation
	 * of the search controller instantiated via the `controllerName`.
	 *
	 * @throws AuraHandledException If the running user has no access to the search class. The message names the class and
	 * says that the user needs access to it. The class is not created and the search does not run.
	 * @throws IllegalArgumentException If the specified `controllerName` is blank or no class of that name can be found.
	 * @throws TypeException If the class found does not implement the `IF_Search` interface. The access check does not run.
	 *
	 * @example
	 * ```apex
	 * Object result = CTRL_ExecuteSearch.executeSearchController('value', 'value', new Map<String, Object>{'key' => 'value'});
	 * ```
	 */
	@AuraEnabled
	public static Object executeSearchController(String controllerName, Object searchTerm, Map<String, Object> searchParameters)
	{
		Type controllerType = UTIL_System.getTypeForClassName(controllerName, IF_Search.class);

		if(!hasClassAccess(controllerType))
		{
			String message = String.format(System.Label.ExecuteSearch_NoAccessToSearchClass, new List<String> {controllerType.getName()});
			AuraHandledException refusal = new AuraHandledException(message);
			refusal.setMessage(message);
			throw refusal;
		}

		return ((IF_Search)controllerType.newInstance()).search(searchTerm, searchParameters);
	}

	/**
	 * @description Checks whether the running user has access to an Apex class, the way Salesforce gives it. Access to an
	 * inner class comes from its outer class, so the check looks up the outer class (see findOuterClassRow). A class that
	 * has no row in the ApexClass table gets no access, even for a user with Author Apex.
	 *
	 * The user has access when one of their permission set assignments in effect either gives the class or holds Author
	 * Apex. SEL_PermissionSetAssignment.isClassGranted and hasAuthorApex say which assignments count.
	 *
	 * @param classType The class to check.
	 *
	 * @return True when the running user may run the class.
	 */
	private static Boolean hasClassAccess(Type classType)
	{
		ApexClass classRow = findOuterClassRow(classType.getName());

		if(classRow == null)
		{
			return false;
		}

		Id userId = UserInfo.getUserId();
		SEL_PermissionSetAssignment assignmentSelector = new SEL_PermissionSetAssignment();

		return assignmentSelector.isClassGranted(userId, classRow.Id) || assignmentSelector.hasAuthorApex(userId);
	}

	/**
	 * @description Finds the ApexClass row of the outer class of a class name. The ApexClass table decides what each part
	 * of the name is:
	 * - one part, such as Outer, is a class with no namespace;
	 * - three parts, such as acme.Outer.Inner, are a namespace, an outer class and an inner class, so acme.Outer is looked
	 * up;
	 * - two parts, such as acme.Outer, are first looked up as the namespace acme and the class Outer. Only when that finds
	 * no row are they read as an outer class and an inner class, and the class acme with no namespace is looked up.
	 *
	 * @param className A class name as Type.getName gives it.
	 *
	 * @return The row of the outer class, or null when the table has no row for it.
	 */
	private static ApexClass findOuterClassRow(String className)
	{
		SEL_ApexClass classSelector = new SEL_ApexClass();
		List<String> nameParts = className.split('\\.');
		String firstTwoParts = nameParts.size() > 1 ? nameParts[0] + UTIL_String.DOT + nameParts[1] : nameParts[0];
		ApexClass classRow = classSelector.findByQualifiedName(firstTwoParts);

		return classRow == null && nameParts.size() == 2 ? classSelector.findByQualifiedName(nameParts[0]) : classRow;
	}
}
