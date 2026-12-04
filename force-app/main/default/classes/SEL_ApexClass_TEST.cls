// SPDX-License-Identifier: Apache-2.0
/**
 * @description Tests for SEL_ApexClass selector methods.
 *
 * @see SEL_ApexClass
 *
 * @author Jason van Beukering
 *
 * @group Selectors
 *
 * @date March 2026, November 2026
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest(seeAllData=false isParallel=true)
private class SEL_ApexClass_TEST
{
	/**
	 * @description A namespace prefix registered in no org, pairing with a real local class name to prove
	 * the dotted lookup filters on the prefix.
	 */
	private static final String UNKNOWN_NAMESPACE_PREFIX = 'NoSuchNamespace';
	/**
	 * @description A search term made only of the two characters that a LIKE filter reads as wildcards: % (any run of
	 * characters) and _ (any one character). No class name holds a %, so a search that matches them as typed finds nothing.
	 */
	private static final String WILDCARD_CHARACTERS_TERM = '%_';
	/**
	 * @description A search term that the names of many of this package's selector classes contain.
	 */
	private static final String SELECTOR_CLASS_PREFIX_TERM = 'SEL_';
	/**
	 * @description The row limit used when the test only needs a few names back.
	 */
	private static final Integer SMALL_ROW_LIMIT = 5;
	/**
	 * @description The row limit for the wildcard search. It is eleven because the editor asks for ten names and one more, to learn
	 * whether more names exist.
	 */
	private static final Integer SEARCH_ROW_LIMIT = 11;
	/**
	 * @description The row limit used to show that the search returns no more names than it is asked for.
	 */
	private static final Integer TWO_ROW_LIMIT = 2;
	/**
	 * @description A class name that comes early in name order. The order test gives it to a class in a namespace.
	 */
	private static final String EARLY_CLASS_NAME = 'AlphaJob';
	/**
	 * @description A class name that comes late in name order. The order test gives it to a class with no namespace and to
	 * a class in a namespace.
	 */
	private static final String LATE_CLASS_NAME = 'ZuluJob';
	/**
	 * @description The order key given to a class with no namespace. It sorts before the key of a class in a namespace.
	 */
	private static final String NO_NAMESPACE_ORDER_KEY = '0';
	/**
	 * @description The order key given to a class in a namespace. It sorts after the key of a class with no namespace.
	 */
	private static final String NAMESPACE_ORDER_KEY = '1';

	/**
	 * @description Tests that getFields returns Name and NamespacePrefix.
	 */
	@IsTest
	private static void shouldReturnDefaultFields()
	{
		List<SObjectField> fields = new SEL_ApexClass().getFields();

		Assert.areEqual(2, fields.size(), 'Should return two fields');
		Assert.isTrue(fields.contains(ApexClass.Name), 'Should contain Name field');
		Assert.isTrue(fields.contains(ApexClass.NamespacePrefix), 'Should contain NamespacePrefix field');
	}

	/**
	 * @description Tests that findByQualifiedName finds this selector's own class by the name it has at run time. In a
	 * package with a namespace that name has the namespace and a dot in front; in an install without one it has no dot. So
	 * the lookup is proved in whichever shape the install has.
	 */
	@IsTest
	private static void shouldFindApexClassByItsQualifiedName()
	{
		ApexClass foundClass = new SEL_ApexClass().findByQualifiedName(SEL_ApexClass.class.getName());

		Assert.isNotNull(foundClass, 'The selector should find its own ApexClass row by its runtime class name');
	}

	/**
	 * @description Tests that findByQualifiedName treats the text before the dot as a namespace prefix:
	 * pairing an unknown prefix with a local class name that does exist proves the dotted form never
	 * falls back to an unqualified name lookup.
	 */
	@IsTest
	private static void shouldReturnNullForUnknownNamespacePrefix()
	{
		String runtimeClassName = SEL_ApexClass.class.getName();
		String localClassName = runtimeClassName.contains(UTIL_String.DOT) ? runtimeClassName.substringAfterLast(UTIL_String.DOT) : runtimeClassName;

		ApexClass foundClass = new SEL_ApexClass().findByQualifiedName(UNKNOWN_NAMESPACE_PREFIX + UTIL_String.DOT + localClassName);

		Assert.isNull(foundClass, 'An unknown namespace prefix must match nothing, even when the local class name exists');
	}

	/**
	 * @description The search returns the classes whose name contains the term, in the order the query asks for: the
	 * classes with no namespace first, then the classes of each namespace, each group in name order.
	 *
	 * When this package is installed without a namespace, its classes have no prefix and are searched like any other, so the selector's own
	 * name is found. When the package has a namespace, the classes in that namespace are left out, so the same name is not
	 * found.
	 */
	@IsTest
	private static void shouldFindTheClassesWhoseNameContainsTheTerm()
	{
		String localClassName = getLocalClassName();

		Test.startTest();

		List<String> classNames = new SEL_ApexClass().findClassNamesContaining(localClassName, new Set<String>(), SMALL_ROW_LIMIT);

		Test.stopTest();

		List<String> orderKeys = new List<String>();

		for(String className : classNames)
		{
			orderKeys.add(getQueryOrderKey(className));
		}

		List<String> sortedKeys = orderKeys.clone();
		sortedKeys.sort();
		Assert.areEqual(sortedKeys, orderKeys, 'Expected the names with no namespace first, then by namespace and name, but the list is ' + classNames);

		if(String.isBlank(UTIL_System.getManagedPackageNamespace()))
		{
			Assert.isTrue(classNames.contains(localClassName), 'Expected the org class whose name holds the term, but the list is ' + classNames);
		}
		else
		{
			Assert.isFalse(classNames.contains(SEL_ApexClass.class.getName()), 'Expected the classes of this package to be left out, but the list is ' + classNames);
		}
	}

	/**
	 * @description The query asks for the classes with no namespace first, then for the classes of each namespace in
	 * namespace order, and in each group for the names in name order.
	 *
	 * So a class with no namespace comes first even when
	 * its name comes later in the alphabet, and of two classes with the same name the one without a namespace comes first.
	 *
	 * This order only decides which names come back when more names match than the row limit allows. The editor sorts the
	 * names it shows by their whole text.
	 *
	 * The rows come from a mock, because no org in reach of this test holds a class in another namespace. The mock sorts
	 * its rows in the order the query asks for.
	 */
	@IsTest
	private static void shouldOrderTheClassesWithNoNamespaceFirstThenByNamespaceAndName()
	{
		TST_Mock.of(ApexClass.SObjectType)
				.withOverride(ApexClass.Name, LATE_CLASS_NAME)
				.withOverride(ApexClass.NamespacePrefix, UNKNOWN_NAMESPACE_PREFIX)
				.build();
		TST_Mock.of(ApexClass.SObjectType)
				.withOverride(ApexClass.Name, EARLY_CLASS_NAME)
				.withOverride(ApexClass.NamespacePrefix, UNKNOWN_NAMESPACE_PREFIX)
				.build();
		TST_Mock.of(ApexClass.SObjectType).withOverride(ApexClass.Name, LATE_CLASS_NAME).build();

		Test.startTest();

		List<String> classNames = new SEL_ApexClass().findClassNamesContaining(SELECTOR_CLASS_PREFIX_TERM, new Set<String>(), SMALL_ROW_LIMIT);

		Test.stopTest();

		Assert.areEqual
				(
						new List<String>
						{
								LATE_CLASS_NAME,
								UNKNOWN_NAMESPACE_PREFIX + UTIL_String.DOT + EARLY_CLASS_NAME,
								UNKNOWN_NAMESPACE_PREFIX + UTIL_String.DOT + LATE_CLASS_NAME
						},
						classNames,
						'Expected the class with no namespace first, then the classes of the namespace in name order'
				);
	}

	/**
	 * @description A term with a dot is read as a namespace, the dot and a part of a class name. The text before the last
	 * dot must be the namespace, and the text after it must be in the class name. Here the namespace exists in no org, so
	 * nothing is found, even though a class of that name exists.
	 */
	@IsTest
	private static void shouldFindNothingWhenTheTermHasANamespaceNoClassHas()
	{
		Test.startTest();

		List<String> classNames = new SEL_ApexClass().findClassNamesContaining
				(
						UNKNOWN_NAMESPACE_PREFIX + UTIL_String.DOT + getLocalClassName(),
						new Set<String>(),
						SMALL_ROW_LIMIT
				);

		Test.stopTest();

		Assert.isTrue(classNames.isEmpty(), 'Expected no class, because no class is in that namespace, but the list is ' + classNames);
	}

	/**
	 * @description A term that starts with a dot has an empty namespace part, which stands for the classes with no
	 * namespace. The text after the dot is matched against the class name.
	 *
	 * When this package is installed without a namespace, the selector's own class has no namespace and is found. When the
	 * package has a namespace, its classes are left out, so it is not found.
	 */
	@IsTest
	private static void shouldReadALeadingDotAsNoNamespace()
	{
		String localClassName = getLocalClassName();

		Test.startTest();

		List<String> classNames = new SEL_ApexClass().findClassNamesContaining(UTIL_String.DOT + localClassName, new Set<String>(), SMALL_ROW_LIMIT);

		Test.stopTest();

		if(String.isBlank(UTIL_System.getManagedPackageNamespace()))
		{
			Assert.isTrue(classNames.contains(localClassName), 'Expected the class with no namespace whose name holds the term, but the list is ' + classNames);
		}
		else
		{
			Assert.isTrue(classNames.isEmpty(), 'Expected no class, because the classes of this package are left out, but the list is ' + classNames);
		}
	}

	/**
	 * @description A term with an empty class name part, such as a namespace and a dot, matches every class of that
	 * namespace, at most as many as the row limit. Here the term is a dot alone, so it matches every class with no
	 * namespace.
	 *
	 * When this package is installed without a namespace, many classes have no namespace, so exactly two come
	 * back. When it has a namespace, never more than two come back.
	 */
	@IsTest
	private static void shouldMatchEveryClassOfTheNamespaceWhenTheNamePartIsEmpty()
	{
		Test.startTest();

		List<String> classNames = new SEL_ApexClass().findClassNamesContaining(UTIL_String.DOT, new Set<String>(), TWO_ROW_LIMIT);

		Test.stopTest();

		assertTwoRowLimitHeld(classNames);
	}

	/**
	 * @description The classes of this package stay left out even when the term names them with the package namespace.
	 * The term is the selector's own name as it is at run time.
	 *
	 * When this package has a namespace, that is the namespace,
	 * a dot and the name, and nothing is found. When it has none, the term has no dot and the class is found.
	 */
	@IsTest
	private static void shouldLeaveOutThePackageClassesEvenWhenTheTermNamesTheirNamespace()
	{
		Test.startTest();

		List<String> classNames = new SEL_ApexClass().findClassNamesContaining(SEL_ApexClass.class.getName(), new Set<String>(), SMALL_ROW_LIMIT);

		Test.stopTest();

		if(String.isBlank(UTIL_System.getManagedPackageNamespace()))
		{
			Assert.isTrue(classNames.contains(SEL_ApexClass.class.getName()), 'Expected the class of this package, but the list is ' + classNames);
		}
		else
		{
			Assert.isTrue(classNames.isEmpty(), 'Expected no class, because the classes of this package are left out, but the list is ' + classNames);
		}
	}

	/**
	 * @description A null or blank entry among the names to leave out is skipped. The other names are still left out.
	 */
	@IsTest
	private static void shouldSkipANullOrBlankNameToLeaveOut()
	{
		String localClassName = getLocalClassName();

		Test.startTest();

		List<String> classNames = new SEL_ApexClass().findClassNamesContaining
				(
						localClassName,
						new Set<String> {null, UTIL_String.EMPTY, SEL_ApexClass.class.getName()},
						SMALL_ROW_LIMIT
				);

		Test.stopTest();

		Assert.isFalse(classNames.contains(SEL_ApexClass.class.getName()), 'Expected the excluded name to be left out, but the list is ' + classNames);
	}

	/**
	 * @description A % or an _ in the term is matched as the character itself, not as a wildcard. If the two were read as
	 * wildcards, the term would match every class in the org.
	 */
	@IsTest
	private static void shouldMatchAPercentSignOrAnUnderscoreAsTyped()
	{
		Test.startTest();

		List<String> classNames = new SEL_ApexClass().findClassNamesContaining(WILDCARD_CHARACTERS_TERM, new Set<String>(), SEARCH_ROW_LIMIT);

		Test.stopTest();

		Assert.isTrue(classNames.isEmpty(), 'Expected no class, because no class name holds a percent sign, but the list is ' + classNames);
	}

	/**
	 * @description A name given to leave out is not returned, even when it contains the term. The editor uses this to
	 * leave out the names its class field already shows. The name is given as it is at run time: with the namespace and a
	 * dot in front when the package has a namespace, and alone when it has none.
	 */
	@IsTest
	private static void shouldLeaveOutTheNamesGivenToExclude()
	{
		String localClassName = getLocalClassName();

		Test.startTest();

		List<String> classNames = new SEL_ApexClass().findClassNamesContaining
				(
						localClassName,
						new Set<String> {SEL_ApexClass.class.getName()},
						SMALL_ROW_LIMIT
				);

		Test.stopTest();

		Assert.isFalse(classNames.contains(SEL_ApexClass.class.getName()), 'Expected the excluded name to be left out, but the list is ' + classNames);
	}

	/**
	 * @description The search names a class that has a namespace with the namespace, a dot and the class name, which is the
	 * form the rest of the editor checks and saves. It names a class without a namespace by its name alone.
	 *
	 * The rows come from a mock, because no org in reach of this test holds a class in another namespace.
	 */
	@IsTest
	private static void shouldNameAClassInANamespaceWithItsNamespace()
	{
		String namespacedClassName = UTIL_Random.randomName();
		String plainClassName = UTIL_Random.randomName();
		TST_Mock.of(ApexClass.SObjectType)
				.withOverride(ApexClass.Name, namespacedClassName)
				.withOverride(ApexClass.NamespacePrefix, UNKNOWN_NAMESPACE_PREFIX)
				.build();
		TST_Mock.of(ApexClass.SObjectType).withOverride(ApexClass.Name, plainClassName).build();

		Test.startTest();

		List<String> classNames = new SEL_ApexClass().findClassNamesContaining(SELECTOR_CLASS_PREFIX_TERM, new Set<String>(), SMALL_ROW_LIMIT);

		Test.stopTest();

		Assert.areEqual
				(
						new Set<String> {UNKNOWN_NAMESPACE_PREFIX + UTIL_String.DOT + namespacedClassName, plainClassName},
						new Set<String>(classNames),
						'Expected the namespaced class with its namespace in front, and the other class by its name alone'
				);
	}

	/**
	 * @description The search returns no more names than the row limit. When this package has no namespace, many of its
	 * classes match the term, so exactly two come back. When it has a namespace, its classes are left out, so only classes
	 * outside that namespace can come back, and never more than two.
	 */
	@IsTest
	private static void shouldReturnNoMoreNamesThanTheRowLimit()
	{
		Test.startTest();

		List<String> classNames = new SEL_ApexClass().findClassNamesContaining(SELECTOR_CLASS_PREFIX_TERM, new Set<String>(), TWO_ROW_LIMIT);

		Test.stopTest();

		assertTwoRowLimitHeld(classNames);
	}

	/**
	 * @description Checks the number of names a search with a row limit of two returned. When this package has no
	 * namespace, many classes have no namespace and match, so exactly two must come back. When it has a namespace, its
	 * classes are left out, so fewer may match, and never more than two may come back.
	 *
	 * @param classNames The names the search returned.
	 */
	private static void assertTwoRowLimitHeld(List<String> classNames)
	{
		if(String.isBlank(UTIL_System.getManagedPackageNamespace()))
		{
			Assert.areEqual(TWO_ROW_LIMIT, classNames.size(), 'Expected exactly as many names as the row limit, but the list is ' + classNames);
		}
		else
		{
			Assert.isTrue(classNames.size() <= TWO_ROW_LIMIT, 'Expected no more names than the row limit, but the list is ' + classNames);
		}
	}

	/**
	 * @description Gives the name of SEL_ApexClass without a namespace prefix, as the ApexClass table stores it.
	 *
	 * @return The class name without its namespace prefix.
	 */
	private static String getLocalClassName()
	{
		String runtimeClassName = SEL_ApexClass.class.getName();
		return runtimeClassName.contains(UTIL_String.DOT) ? runtimeClassName.substringAfterLast(UTIL_String.DOT) : runtimeClassName;
	}

	/**
	 * @description Gives the text that sorts a returned name in the order the query asks for: a name with no namespace
	 * before a name in a namespace, then by namespace, then by name, without regard to letter case.
	 *
	 * @param className A returned name, with or without a namespace and a dot in front.
	 *
	 * @return The text to sort the name by.
	 */
	private static String getQueryOrderKey(String className)
	{
		String lowerCaseName = className.toLowerCase();
		return lowerCaseName.contains(UTIL_String.DOT) ? NAMESPACE_ORDER_KEY + lowerCaseName : NO_NAMESPACE_ORDER_KEY + lowerCaseName;
	}
}