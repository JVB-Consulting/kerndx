// SPDX-License-Identifier: Apache-2.0
/**
 * @description Selector for ApexTypeImplementor, the setup table that lists which Apex classes implement which
 * interfaces. The Scheduled Job editor takes its list of Schedulable classes from here. The read uses the table only:
 * it loads no class and creates no instance, so a class that does not compile cannot break the list.
 *
 * @see SEL_Base
 * @see SEL_ApexTypeImplementor_TEST
 *
 * @author Jason van Beukering
 *
 * @group Selectors
 *
 * @date November 2026
 *
 * @since 1.13
 */
public inherited sharing class SEL_ApexTypeImplementor extends SEL_Base
{
	/**
	 * @description The full name of the Schedulable interface, System.Schedulable. The table stores the two parts in two
	 * fields: the namespace (System) in InterfaceNamespacePrefix, and the name (Schedulable) in InterfaceName. A filter on
	 * InterfaceName with the full name matches no row.
	 */
	private static final String SCHEDULABLE_FULL_NAME = Schedulable.class.getName();

	/**
	 * @description Reads the ApexTypeImplementor table. Every query skips the running user's object and field permission
	 * checks (system mode). Creating the selector runs no query.
	 */
	public SEL_ApexTypeImplementor()
	{
		super(ApexTypeImplementor.SObjectType);
	}

	/**
	 * @description Returns the fields every query of this selector reads: the class name and its namespace prefix.
	 *
	 * @return The ApexTypeImplementor field tokens.
	 */
	public override List<SObjectField> getFields()
	{
		return new List<SObjectField> {ApexTypeImplementor.ClassName, ApexTypeImplementor.ClassNamespacePrefix};
	}

	/**
	 * @description This selector always runs in system mode, whatever the UserModeQueries_Enabled feature flag says. The
	 * users who edit scheduled jobs usually cannot read this setup table with their own permissions (user mode), so a
	 * read in user mode would return no rows and the editor would show no classes.
	 *
	 * @return True: this selector needs system mode.
	 */
	public override Boolean systemModeRequired()
	{
		return true;
	}

	/**
	 * @description Returns the names of the classes that implement Schedulable and can be created, in the order of their
	 * class names. The read leaves out:
	 * - an abstract class, because it cannot be created (the IsConcrete field);
	 * - an inner class (a class written inside another class), whose name holds a dot. The query cannot leave these out
	 * itself, so the loop drops them.
	 *
	 * A class of another namespace is named with its prefix, a dot and its name (kern.SCHED_PurgeRecords). A class with no
	 * prefix keeps its plain name. A test class that implements Schedulable is listed too, because the table does not
	 * mark test classes.
	 *
	 * @return The class names, each one ready to pass to the scheduler.
	 *
	 * @since 1.13
	 */
	public List<String> findConcreteSchedulableClassNames()
	{
		List<String> classNames = new List<String>();

		List<ApexTypeImplementor> rows = query
				.condition(ApexTypeImplementor.InterfaceName).equals(SCHEDULABLE_FULL_NAME.substringAfter(UTIL_String.DOT))
				.andCondition(ApexTypeImplementor.InterfaceNamespacePrefix).equals(SCHEDULABLE_FULL_NAME.substringBefore(UTIL_String.DOT))
				.andCondition(ApexTypeImplementor.IsConcrete).equals(true)
				.orderBy(ApexTypeImplementor.ClassName).ascending()
				.toList();

		for(ApexTypeImplementor row : rows)
		{
			if(row.ClassName.contains(UTIL_String.DOT))
			{
				continue;
			}

			classNames.add(String.isBlank(row.ClassNamespacePrefix) ? row.ClassName : row.ClassNamespacePrefix + UTIL_String.DOT + row.ClassName);
		}

		return classNames;
	}
}
