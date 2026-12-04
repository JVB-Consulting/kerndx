// SPDX-License-Identifier: Apache-2.0
/**
 * @description Selector for the ApexClass SObject. Finds the row of a class by its name, and searches classes by name.
 * The search covers every namespace and the classes with no namespace, but leaves out the classes in this package's own
 * namespace. It reads the class table only and loads no class.
 *
 * @see SEL_Base
 * @see SEL_ApexClass_TEST
 *
 * @author Jason van Beukering
 *
 * @group Selectors
 *
 * @date March 2026, November 2026
 */
public inherited sharing class SEL_ApexClass extends SEL_Base
{
	/**
	 * @description Reads the Apex classes in the org (ApexClass). Every query skips the running user's object and field permission checks (system mode). Creating the selector runs
	 * no query.
	 */
	public SEL_ApexClass()
	{
		super(ApexClass.SObjectType);
	}

	/**
	 * @description Returns the core fields for ApexClass queries.
	 *
	 * @return List of ApexClass SObjectField tokens
	 */
	public override List<SObjectField> getFields()
	{
		return new List<SObjectField> {ApexClass.Name, ApexClass.NamespacePrefix};
	}

	/**
	 * @description Says that this selector always runs in system mode, whatever the UserModeQueries_Enabled feature flag
	 * says. Most users cannot see the ApexClass table (they lack View All Data and View Setup), so a read in user mode would
	 * find nothing, and the code that finds classes (scheduler registration, the type resolvers) would stop working without
	 * an error.
	 *
	 * @return True, because this selector needs system mode.
	 */
	public override Boolean systemModeRequired()
	{
		return true;
	}

	/**
	 * @description Finds the ApexClass row for a class name that may carry a namespace prefix: a dotted
	 * name matches its local name under that prefix, an undotted name matches under a null prefix (the
	 * unmanaged deployment shape). Owning this split here keeps callers namespace-robust without each
	 * re-deriving it.
	 *
	 * @param qualifiedClassName The class name, optionally namespace-qualified with a dot.
	 *
	 * @return The matching ApexClass row, or null when none exists.
	 */
	public ApexClass findByQualifiedName(String qualifiedClassName)
	{
		Boolean isNamespaced = qualifiedClassName.contains(UTIL_String.DOT);
		return (ApexClass)findFirstByFields(new Map<SObjectField, Object>
		{
				ApexClass.Name => isNamespaced ? qualifiedClassName.substringAfterLast(UTIL_String.DOT) : qualifiedClassName,
				ApexClass.NamespacePrefix => isNamespaced ? qualifiedClassName.substringBeforeLast(UTIL_String.DOT) : null
		});
	}

	/**
	 * @description Searches the Apex classes by name and returns the names that contain the search term. The class
	 * description says which classes are searched.
	 *
	 * The package's own classes are left out because only the global ones can be scheduled from outside the package, and
	 * the Scheduled Job editor already lists every one of those. When this package is deployed without a namespace, its
	 * classes have no prefix and are searched like any other.
	 *
	 * A term with a dot, such as acme.SCH, is read as a namespace, a dot and a part of a class name. The text before the
	 * last dot must be the namespace, in any letter case, and the text after it must be in the class name.
	 *
	 * When nothing follows the dot, every class of that namespace matches. When nothing comes before the dot, the term
	 * stands for the classes with no namespace. The classes in this package's own namespace stay left out even when the
	 * term names that namespace.
	 *
	 * The class name part is matched character for character. A % or an _ in it matches only that character, and never
	 * stands for other characters as it would in a LIKE pattern. The term reaches the query as bound values, never as
	 * query text.
	 *
	 * @param searchTerm The text to find in a class name, with or without a namespace and a dot in front. It must not be
	 * null: a null term throws an error.
	 * @param excludedClassNames Class names to leave out of the answer. A name is compared without its namespace, so
	 * acme.SCHED_Archive leaves out every class named SCHED_Archive, in any namespace or in none. A null or blank entry is
	 * skipped, and an empty set leaves nothing out. The set itself must not be null: a null set throws an error.
	 * @param rowLimit The largest number of names to return. It must not be null: a null limit would drop the limit.
	 *
	 * @return The matching class names, at most rowLimit of them. A class with a namespace is named with the namespace, a
	 * dot and the class name; a class without one by its name alone. The classes with no namespace come first, then the
	 * classes of each namespace in namespace order, and each group is in order of class name. This order only decides
	 * which names come back when more names match than rowLimit. A caller that shows the names sorts them itself.
	 *
	 * @since 1.13
	 */
	public List<String> findClassNamesContaining(String searchTerm, Set<String> excludedClassNames, Integer rowLimit)
	{
		List<ApexClass> rows = query
				.addCondition(new QRY_Condition.FieldCondition(ApexClass.Name).containsLiteral(getClassNamePart(searchTerm)))
				.addCondition(buildTypedNamespaceCondition(searchTerm))
				.addCondition(buildOutsidePackageNamespaceCondition())
				.addCondition(buildExcludedNamesCondition(excludedClassNames))
				.orderBy(ApexClass.NamespacePrefix).ascending().nullsFirst()
				.orderBy(ApexClass.Name).ascending()
				.withLimit(rowLimit)
				.toList();

		List<String> classNames = new List<String>();

		for(ApexClass row : rows)
		{
			classNames.add(String.isBlank(row.NamespacePrefix) ? row.Name : row.NamespacePrefix + UTIL_String.DOT + row.Name);
		}

		return classNames;
	}

	/**
	 * @description Gives the class name part of a search term or of a class name: the text after the last dot, or the
	 * whole text when it has no dot.
	 *
	 * @param nameOrSearchTerm The search term or class name, with or without a namespace and a dot in front.
	 *
	 * @return The class name part. It is empty when nothing follows the last dot.
	 */
	private static String getClassNamePart(String nameOrSearchTerm)
	{
		return nameOrSearchTerm.contains(UTIL_String.DOT) ? nameOrSearchTerm.substringAfterLast(UTIL_String.DOT) : nameOrSearchTerm;
	}

	/**
	 * @description Builds the condition on the namespace that a search term names. The namespace is the text before the
	 * last dot, and it must equal the class namespace; the query compares the two without regard to letter case. An empty
	 * namespace part stands for the classes with no namespace. The namespace reaches the query as a bound value.
	 *
	 * @param searchTerm The search term, with or without a namespace and a dot in front.
	 *
	 * @return The condition, or null when the term has no dot. The query builder ignores a null condition.
	 */
	private static QRY_Condition.FieldCondition buildTypedNamespaceCondition(String searchTerm)
	{
		if(!searchTerm.contains(UTIL_String.DOT))
		{
			return null;
		}

		String typedNamespace = searchTerm.substringBeforeLast(UTIL_String.DOT);
		return new QRY_Condition.FieldCondition(ApexClass.NamespacePrefix, QRY_Condition.Operator.EQUALS, String.isBlank(typedNamespace) ? null : typedNamespace);
	}

	/**
	 * @description Builds the condition that leaves out the classes in this package's own namespace. The comparison also
	 * keeps the classes with no namespace, because in a query a blank field never equals a value. When this package has no
	 * namespace, nothing is left out by namespace, so there is no condition.
	 *
	 * @return The condition, or null when this package has no namespace. The query builder ignores a null condition.
	 */
	private static QRY_Condition.FieldCondition buildOutsidePackageNamespaceCondition()
	{
		String packageNamespace = UTIL_System.getManagedPackageNamespace();
		return String.isBlank(packageNamespace) ? null : new QRY_Condition.FieldCondition(ApexClass.NamespacePrefix, QRY_Condition.Operator.NOT_EQUALS, packageNamespace);
	}

	/**
	 * @description Builds the condition that leaves out the classes of the given names: Name is not one of the names. Each
	 * name is compared without its namespace, so it leaves out the classes of that name in every namespace. A null or blank
	 * name is skipped. The names reach the query as bound values.
	 *
	 * @param classNames The class names, each with or without a namespace in front.
	 *
	 * @return The condition, or null when no name is left to leave out. The query builder ignores a null condition.
	 */
	private static QRY_Condition.SetCondition buildExcludedNamesCondition(Set<String> classNames)
	{
		List<Object> namesWithoutNamespace = new List<Object>();

		for(String className : classNames)
		{
			if(String.isNotBlank(className))
			{
				namesWithoutNamespace.add(getClassNamePart(className));
			}
		}

		String nameField = UTIL_SObjectDescribe.getCachedFieldName(ApexClass.Name);
		return namesWithoutNamespace.isEmpty() ? null : new QRY_Condition.SetCondition(nameField, QRY_Condition.Operator.NOT_IN, namesWithoutNamespace);
	}
}