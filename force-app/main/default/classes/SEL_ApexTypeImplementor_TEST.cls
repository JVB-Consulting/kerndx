// SPDX-License-Identifier: Apache-2.0
/**
 * @description Tests for SEL_ApexTypeImplementor, the selector that lists the Schedulable classes of the org from the
 * ApexTypeImplementor table.
 *
 * @see SEL_ApexTypeImplementor
 *
 * @author Jason van Beukering
 *
 * @group Selectors
 *
 * @date November 2026
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest(seeAllData=false isParallel=true)
private class SEL_ApexTypeImplementor_TEST
{
	/**
	 * @description A namespace prefix that no installed package uses. It stands for the prefix of a class that belongs
	 * to another package.
	 */
	private static final String OTHER_NAMESPACE_PREFIX = 'zzother';
	/**
	 * @description The name of a mocked class that belongs to another package.
	 */
	private static final String OTHER_PACKAGE_CLASS_NAME = 'ZzOtherPackageJob';
	/**
	 * @description The name of a mocked class that belongs to the org itself, so it has no namespace prefix.
	 */
	private static final String OWN_CLASS_NAME = 'ZzOwnJob';
	/**
	 * @description The name of a mocked inner class: the name of its outer class, a dot, and its own name.
	 */
	private static final String INNER_CLASS_NAME = OWN_CLASS_NAME + UTIL_String.DOT + 'InnerJob';

	/**
	 * @description Runs the real query and checks the list it gives. A Schedulable class of this package is in it. The
	 * abstract SCHED_Base is not, because an abstract class cannot be scheduled. SEL_ApexClass is not, because it does
	 * not implement Schedulable. The names come back in name order.
	 */
	@IsTest
	private static void shouldReturnTheConcreteSchedulableClassesOfThisPackage()
	{
		Test.startTest();

		List<String> classNames = new SEL_ApexTypeImplementor().findConcreteSchedulableClassNames();

		Test.stopTest();

		Assert.isTrue(classNames.contains(SCHED_DeactivateUsers.class.getName()), 'Expected the list to hold a Schedulable class of this package');
		Assert.isFalse(classNames.contains(SCHED_Base.class.getName()), 'Expected the list to leave out an abstract Schedulable class');
		Assert.isFalse(classNames.contains(SEL_ApexClass.class.getName()), 'Expected the list to leave out a class that is not Schedulable');

		for(Integer index = 1; index < classNames.size(); index++)
		{
			String previousPlainName = getNameWithoutPrefix(classNames[index - 1]).toLowerCase();
			String currentPlainName = getNameWithoutPrefix(classNames[index]).toLowerCase();
			Assert.isTrue
					(
							previousPlainName.compareTo(currentPlainName) <= 0,
							'Expected the names in name order, but ' + classNames[index - 1] + ' comes before ' + classNames[index]
					);
		}
	}

	/**
	 * @description A class of another package is named with its namespace prefix, a dot and its name, so the scheduler
	 * can find it. A class of the org itself has no prefix and keeps its plain name.
	 */
	@IsTest
	private static void shouldNameAClassOfAnotherNamespaceWithItsPrefix()
	{
		TST_Mock.of(ApexTypeImplementor.SObjectType)
				.withOverride(ApexTypeImplementor.ClassName, OTHER_PACKAGE_CLASS_NAME)
				.withOverride(ApexTypeImplementor.ClassNamespacePrefix, OTHER_NAMESPACE_PREFIX)
				.build();
		TST_Mock.of(ApexTypeImplementor.SObjectType).withOverride(ApexTypeImplementor.ClassName, OWN_CLASS_NAME).build();

		Test.startTest();

		List<String> classNames = new SEL_ApexTypeImplementor().findConcreteSchedulableClassNames();

		Test.stopTest();

		Assert.isTrue
				(
						classNames.contains(OTHER_NAMESPACE_PREFIX + UTIL_String.DOT + OTHER_PACKAGE_CLASS_NAME),
						'Expected the class of another package to carry its namespace prefix, but the list is ' + classNames
				);
		Assert.isTrue(classNames.contains(OWN_CLASS_NAME), 'Expected the class of the org to keep its plain name, but the list is ' + classNames);
	}

	/**
	 * @description An inner class (a class written inside another class) is left out of the list, because the
	 * scheduler lists top-level classes only. The top-level class next to it stays in the list.
	 */
	@IsTest
	private static void shouldLeaveOutAnInnerClass()
	{
		TST_Mock.of(ApexTypeImplementor.SObjectType).withOverride(ApexTypeImplementor.ClassName, INNER_CLASS_NAME).build();
		TST_Mock.of(ApexTypeImplementor.SObjectType).withOverride(ApexTypeImplementor.ClassName, OWN_CLASS_NAME).build();

		Test.startTest();

		List<String> classNames = new SEL_ApexTypeImplementor().findConcreteSchedulableClassNames();

		Test.stopTest();

		Assert.areEqual(new List<String> {OWN_CLASS_NAME}, classNames, 'Expected only the top-level class in the list');
	}

	/**
	 * @description Gives the part of a class name after its last dot. The query sorts by this part, because the prefix is
	 * added after the sort. A name without a dot is returned as it is.
	 *
	 * @param className The class name, with or without a namespace prefix.
	 *
	 * @return The class name without its namespace prefix.
	 */
	private static String getNameWithoutPrefix(String className)
	{
		return className.contains(UTIL_String.DOT) ? className.substringAfterLast(UTIL_String.DOT) : className;
	}
}
