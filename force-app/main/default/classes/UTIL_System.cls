// SPDX-License-Identifier: Apache-2.0
/**
 * @description Namespace, type resolution, and platform utility methods. Provides runtime introspection
 * for managed package namespace detection, class type resolution, API version retrieval,
 * and session management.
 *
 * @see UTIL_System_TEST
 *
 * @author Jason van Beukering
 *
 * @group Utilities
 *
 * @date February 2026, November 2026
 *
 * @since 1.0
 *
 * @example
 * ```apex
 * String namespace = UTIL_System.getManagedPackageNamespace();
 * Type handlerType = UTIL_System.getTypeForClassName('TRG_SetFoobarDefaults');
 * Type validated = UTIL_System.getTypeForClassName('TRG_SetFoobarDefaults', IF_Trigger.BeforeInsert.class);
 * ```
 */
@SuppressWarnings('PMD.CyclomaticComplexity,PMD.CognitiveComplexity,PMD.AvoidGlobalModifier')
global inherited sharing class UTIL_System
{
	/**
	 * @description The message of the exception assertTypeAssignable throws when a type cannot be used where another type is
	 * expected. The first placeholder takes the expected type and the second the type that was found.
	 */
	@TestVisible
	private static final String ERROR_TYPE_NOT_ASSIGNABLE = 'Resolved type "{1}" is not assignable to expected type "{0}".';

	/**
	 * @description The message of the exception getTypeForClassName throws when no class with the given name can be found. The
	 * placeholder takes the class name that was asked for.
	 */
	@TestVisible
	private static final String ERROR_TYPE_NOT_FOUND = 'Unable to resolve type for class "{0}".';

	/**
	 * @description Name of this utility, always skipped so its own frames are never returned as the
	 * external caller by `resolveExternalCaller`. Derived from `class.getName()` so it stays correct
	 * if the class is renamed; in a managed install this is the namespaced form, but the namespace
	 * skip already covers this utility's frames there, so the value only needs to match in an
	 * unmanaged org (where `getName()` yields the bare class name).
	 */
	private static final String STACK_SELF_CLASS_NAME = UTIL_System.class.getName();

	/**
	 * @description Stack-frame location suffix (`: line N, column M`) trimmed off each frame
	 * before the class/method portion is extracted.
	 */
	private static final String STACK_LOCATION_DELIMITER = ': line ';

	/**
	 * @description Leading qualifier on Apex class stack frames (`Class.<name>.<method>`). The logging engine uses it to
	 * anchor a framework frame prefix to the start of a frame.
	 */
	public static final String STACK_CLASS_PREFIX = 'Class.';

	/**
	 * @description Leading qualifier on Apex trigger stack frames (`Trigger.<name>`).
	 */
	private static final String STACK_TRIGGER_PREFIX = 'Trigger.';

	/**
	 * @description Frame format rendered in a subscriber org for managed-package code, where the
	 * platform obfuscates package internals: each contiguous run of package frames collapses to a
	 * single parenthesized-namespace line (e.g. `(kern)`), with no `Class.` qualifier and no
	 * location suffix. Such a frame is framework-internal and is never the external caller.
	 */
	private static final String STACK_OBFUSCATED_FRAME_FORMAT = '({0})';

	/**
	 * @description A session Id of the running user that can be used for API calls. It is read once per transaction, on first
	 * use, by rendering the Visualforce page UTIL_GetApiEnabledSessionId and taking the text between `[[` and `]]`. A test cannot
	 * render a page, so in a test the value is a fixed dummy that is not a real session.
	 */
	private static final String apiEnabledSessionId
	{
		get
		{
			if(apiEnabledSessionId == null)
			{
				//NB: GetContent cannot be called in a unit test as it results in the following error "Methods defined as TestMethod do not support getContent call"
				// Placeholder session ID — obviously fake, never resolves. Real format substituted at runtime.
				final String dummyPageContent = '<html>\n' +
						'<body>[[00DXX0000000000!XX_NOT_A_REAL_SESSION_ID_TEST_DUMMY_XX]]\n' +
						'</body>\n' +
						'</html>';

				String pageContent = Test.isRunningTest() ? dummyPageContent : Page.UTIL_GetApiEnabledSessionId.getContent().toString();

				apiEnabledSessionId = UTIL_String.substringBetween(pageContent, '[[', ']]');
			}

			return apiEnabledSessionId;
		}
		set;
	}

	/**
	 * @description The namespace this class runs under, worked out once per transaction from this class's own name on first use.
	 * It is the value getManagedPackageNamespace returns.
	 */
	private static final String currentNamespace
	{
		get
		{
			if(currentNamespace == null)
			{
				currentNamespace = getClassNamespace(UTIL_System.class.getName());
			}

			return currentNamespace;
		}
		set;
	}

	/**
	 * @description The answers already given in this transaction to "is this first word a namespace that holds this
	 * class", keyed by the two words joined with a dot, so a location is looked up once however many entries it writes.
	 */
	@TestVisible
	private static final Map<String, Boolean> namespaceAnswersByLocation
	{
		get
		{
			if(namespaceAnswersByLocation == null)
			{
				namespaceAnswersByLocation = new Map<String, Boolean>();
			}

			return namespaceAnswersByLocation;
		}
		set;
	}

	/**
	 * @description Will determine the namespace for the current execution context
	 * with double-underscore delimiter for SObject field/relationship prefixing.
	 *
	 * @return Empty String or the namespace with '__' suffix
	 *
	 * @example
	 * ```apex
	 * String prefix = UTIL_System.getManagedPackageNamespacePrefix(); // e.g. 'kern__' or ''
	 * ```
	 */
	public static String getManagedPackageNamespacePrefix()
	{
		return getManagedPackageNamespacePrefix(UTIL_String.DOUBLE_UNDERSCORE);
	}

	/**
	 * @description Will determine the namespace for the current execution context;
	 * ie. Is code currently running sitting in a package and the namespace of the package
	 * and add the provided delimiter (if a namespace exists)
	 *
	 * @param delimiter The delimiter for the item
	 *
	 * @return Empty String or the namespace with prefix
	 *
	 * @since 1.0
	 *
	 * @example
	 * ```apex
	 * // Returns 'Sfdc_Surveys.' when namespace exists with '.' delimiter
	 * String namespaceWithDot = UTIL_System.getManagedPackageNamespacePrefix('.');
	 * // Returns 'Sfdc_Surveys__' when namespace exists with '__' delimiter
	 * String namespaceWithUnderscores = UTIL_System.getManagedPackageNamespacePrefix('__');
	 * // Returns '' when namespace does not exist
	 * ```
	 */
	global static String getManagedPackageNamespacePrefix(String delimiter)
	{
		return getNamespacePrefix(getManagedPackageNamespace(), delimiter);
	}

	/**
	 * @description Will determine the namespace for the current execution context;
	 * ie. Is code currently running sitting in a package and the namespace of the package
	 *
	 * @return Empty String or the package namespace
	 *
	 * @since 1.0
	 *
	 * @example
	 * ```apex
	 * String namespace = UTIL_System.getManagedPackageNamespace(); // e.g. 'kern' or ''
	 * ```
	 */
	global static String getManagedPackageNamespace()
	{
		return currentNamespace;
	}

	/**
	 * @description Will extract the namespace out of a class name, expects the class to be a top level class
	 *
	 * @param className The name of the class
	 *
	 * @return Empty String or the namespace
	 *
	 * @since 1.0
	 *
	 * @example
	 * ```apex
	 * String namespace = UTIL_System.getClassNamespace('kern.UTIL_System'); // 'kern'
	 * String empty = UTIL_System.getClassNamespace('MyClass'); // ''
	 * ```
	 */
	global static String getClassNamespace(String className)
	{
		String namespaceOfClass = UTIL_String.EMPTY;

		if(String.isNotBlank(className))
		{
			List<String> classNameParts = UTIL_String.split(className, '\\.', 2);
			namespaceOfClass = classNameParts.size() > 1 ? classNameParts.iterator().next() : UTIL_String.EMPTY;
		}

		return namespaceOfClass;
	}

	/**
	 * @description Says whether a class named `className` exists in a namespace named `namespace`, as the code that asks
	 * can see it. Apex answers from its class registry, never from a query, and the answer is remembered for the rest of
	 * the transaction. A blank namespace or class name is never a match, and an outer class is not a namespace for its
	 * inner classes.
	 *
	 * @param namespace The word that may be a namespace.
	 * @param className The word that may be a class in that namespace.
	 *
	 * @return True when Apex can see a class of that name in that namespace.
	 *
	 * @example
	 * ```apex
	 * Boolean isNamespace = UTIL_System.isClassInNamespace('System', 'Url'); // true
	 * ```
	 */
	public static Boolean isClassInNamespace(String namespace, String className)
	{
		if(String.isBlank(namespace) || String.isBlank(className))
		{
			return false;
		}

		String location = namespace + UTIL_String.DOT + className;
		Boolean isKnownClass = namespaceAnswersByLocation.get(location);

		if(isKnownClass == null)
		{
			isKnownClass = Type.forName(namespace, className) != null;
			namespaceAnswersByLocation.put(location, isKnownClass);
		}

		return isKnownClass;
	}

	/**
	 * @description Returns the first frame on the current call stack that is outside the framework —
	 * the external (subscriber) caller — formatted as `Class.method`. A frame is treated as
	 * framework when it carries the managed-package namespace prefix (managed install), is the
	 * subscriber-org obfuscated form `(namespace)`, belongs to this utility, or names one of
	 * `frameworkClassNames` (used in an unmanaged org, where frames are not namespace-qualified).
	 * Returns `fallback` when no external frame can be identified.
	 *
	 * Framework-internal (`public`, not `global`): provenance plumbing for callers such as
	 * `UTIL_BypassAudit`, not a subscriber-facing API.
	 *
	 * @param frameworkClassNames Bare class names whose frames are skipped in addition to this
	 *                            utility — supply the calling framework helpers so an unmanaged org
	 *                            walks past them to the real caller. May be `null`.
	 * @param fallback The value returned when the stack contains no external frame.
	 *
	 * @return The first external caller frame as `Class.method`, or `fallback`.
	 *
	 * @since 1.0
	 *
	 * @example
	 * ```apex
	 * String caller = UTIL_System.resolveExternalCaller(new Set<String>{'UTIL_BypassAudit'}, 'unknown');
	 * ```
	 */
	public static String resolveExternalCaller(Set<String> frameworkClassNames, String fallback)
	{
		Set<String> skipClasses = frameworkClassNames == null ? new Set<String>() : frameworkClassNames.clone();
		skipClasses.add(STACK_SELF_CLASS_NAME);
		return findExternalFrame(new DmlException().getStackTraceString().split(UTIL_String.LF), getManagedPackageNamespace(), skipClasses, fallback);
	}

	/**
	 * @description Returns the first frame in `stackLines` that is not a framework frame, formatted
	 * as `Class.method`, or `fallback` when every frame is a framework frame.
	 *
	 * @param stackLines The split stack-trace lines, innermost first.
	 * @param namespace The managed-package namespace (`kern`), or blank in an unmanaged org.
	 * @param frameworkClassNames Bare class names whose frames are skipped (alongside any namespaced frame).
	 * @param fallback The value returned when no external frame exists.
	 *
	 * @return The first non-framework frame as `Class.method`, or `fallback`.
	 */
	@TestVisible
	private static String findExternalFrame(List<String> stackLines, String namespace, Set<String> frameworkClassNames, String fallback)
	{
		for(String stackLine : stackLines)
		{
			String frame = externalFrame(stackLine, namespace, frameworkClassNames);
			if(frame != null)
			{
				return frame;
			}
		}
		return fallback;
	}

	/**
	 * @description Takes the qualifier off the front of a stack frame's location. The platform opens an Apex class frame with
	 * `Class.` and a trigger frame with `Trigger.`; what follows is the class and method, or the trigger's own name. A location
	 * that opens with neither, or a null one, comes back unchanged.
	 *
	 * @param location The part of a stack-trace line before its `: line N, column M` suffix, or null.
	 *
	 * @return The location without its `Class.` or `Trigger.` qualifier.
	 */
	public static String stripFrameQualifier(String location)
	{
		if(location?.startsWith(STACK_CLASS_PREFIX) == true)
		{
			return location.substring(STACK_CLASS_PREFIX.length());
		}
		return location?.startsWith(STACK_TRIGGER_PREFIX) == true ? location.substring(STACK_TRIGGER_PREFIX.length()) : location;
	}

	/**
	 * @description Extracts the `Class.method` portion of a single stack-trace line, or returns
	 * `null` when the line is a framework frame that should be skipped. A frame is framework when it
	 * carries the package namespace prefix (managed install), is the subscriber-org obfuscated form
	 * `(namespace)`, or its top-level class is in `frameworkClassNames`.
	 *
	 * @param stackLine A single stack-trace line (e.g. `Class.Foo.bar: line 3, column 1`).
	 * @param namespace The managed-package namespace (`kern`), or blank in an unmanaged org.
	 * @param frameworkClassNames Bare class names whose frames are treated as framework.
	 *
	 * @return The frame as `Class.method`, or `null` if it is a framework frame.
	 */
	@TestVisible
	private static String externalFrame(String stackLine, String namespace, Set<String> frameworkClassNames)
	{
		Integer locationIndex = stackLine.indexOf(STACK_LOCATION_DELIMITER);
		String frame = locationIndex >= 0 ? stackLine.substring(0, locationIndex) : stackLine;

		frame = stripFrameQualifier(frame);

		if(String.isBlank(frame))
		{
			return null;
		}

		List<String> segments = frame.split('\\.');
		Boolean namespaced = String.isNotBlank(namespace) && namespace.equals(segments[0]) && segments.size() > 1;
		Boolean obfuscatedNamespaced = String.isNotBlank(namespace)
				&& frame.startsWith(String.format(STACK_OBFUSCATED_FRAME_FORMAT, new List<String> {namespace}));
		String topLevelClass = namespaced ? segments[1] : segments[0];

		if(namespaced || obfuscatedNamespaced || frameworkClassNames.contains(topLevelClass))
		{
			return null;
		}
		return frame;
	}

	/**
	 * @description Will calculate namespace prefix with double-underscore delimiter for SObject field/relationship prefixing.
	 *
	 * @param namespace The provided namespace
	 *
	 * @return Empty String or the namespace with '__' suffix
	 *
	 * @example
	 * ```apex
	 * String prefix = UTIL_System.getNamespacePrefix('kern'); // 'kern__'
	 * ```
	 */
	public static String getNamespacePrefix(String namespace)
	{
		return getNamespacePrefix(namespace, UTIL_String.DOUBLE_UNDERSCORE);
	}

	/**
	 * @description Will calculate namespace prefix as follows:
	 * if the namespace exists - namespace + delimiter
	 * else Empty String
	 *
	 * @param namespace The provided namespace
	 * @param delimiter The delimiter for the item
	 *
	 * @return Empty String or the namespace with prefix
	 *
	 * @since 1.0
	 *
	 * @example
	 * ```apex
	 * String prefix = UTIL_System.getNamespacePrefix('kern', '.'); // 'kern.'
	 * ```
	 */
	global static String getNamespacePrefix(String namespace, String delimiter)
	{
		return String.isNotBlank(namespace) ? namespace + delimiter : UTIL_String.EMPTY;
	}

	/**
	 * @description Will return the Type for a given object class name
	 *
	 * @param className The class name to find a type for (please ensure that you prefix namespace if required)
	 * @param expectedType The expected type that the type for the class is assignable from
	 *
	 * @return The type of the object
	 *
	 * @throws IllegalArgumentException If no type if found for the given class name
	 * @throws TypeException if the type is not compatible with the expected type
	 *
	 * @see Type.isAssignableFrom
	 *
	 * @since 1.0
	 *
	 * @example
	 * ```apex
	 * Type classType = UTIL_System.getTypeForClassName('UTIL_System', Object.class);
	 * ```
	 */
	global static Type getTypeForClassName(String className, Type expectedType)
	{
		Type actualType = getTypeForClassName(className);

		assertTypeAssignable(expectedType, actualType);

		return actualType;
	}

	/**
	 * @description Will return the Type for a given object class name
	 *
	 * @param className The class name to find a type for (please ensure that you prefix namespace if required)
	 *
	 * @return The type of the object
	 *
	 * @throws IllegalArgumentException If no type if found for the given class name
	 *
	 * @since 1.0
	 *
	 * @example
	 * ```apex
	 * Type classType = UTIL_System.getTypeForClassName('UTIL_System');
	 * ```
	 */
	global static Type getTypeForClassName(String className)
	{
		Type classType = findTypeForClassName(className);

		if(classType == null)
		{
			throw new IllegalArgumentException(String.format(ERROR_TYPE_NOT_FOUND, new List<String> {className}));
		}

		return classType;
	}

	/**
	 * @description Finds the Type of a class from its name. The search goes through the package's type resolver and then
	 * through any custom type resolver your org has set up (see UTIL_TypeResolver). Returns null when no class of that
	 * name is found.
	 *
	 * A class that is found but does not compile is not answered with null: Salesforce throws a System.TypeException
	 * when the class is loaded, and this method passes that error on to you.
	 *
	 * @param className The class name to resolve.
	 *
	 * @return The resolved Type, or null when no class of that name is found.
	 *
	 * @throws System.TypeException When a class of that name is found but does not compile. An error thrown by a custom
	 * type resolver that your org has set up also reaches the caller.
	 *
	 * @since 1.0
	 *
	 * @example
	 * ```apex
	 * Type classType = UTIL_System.findTypeForClassName('SCHED_DeactivateUsers');
	 * ```
	 */
	global static Type findTypeForClassName(String className)
	{
		UTIL_TypeResolver.INT_ClassTypeResolver resolver = UTIL_TypeResolver.getClassResolver();
		return resolver?.resolveType(className);
	}

	/**
	 * @description Finds the Type of a class from its name, and checks that the class is of the expected type: it extends
	 * that class or implements that interface. Returns null when no class of that name is found, or when the class found
	 * is not of the expected type.
	 *
	 * The search goes through the package's type resolver and then through any custom type resolver your org has set up
	 * (see UTIL_TypeResolver).
	 *
	 * A class that is found but does not compile is not answered with null: Salesforce throws a System.TypeException
	 * when the class is loaded, and this method passes that error on to you.
	 *
	 * @param className The class name to resolve.
	 * @param expectedType The type the class must extend or implement.
	 *
	 * @return The resolved Type, or null when no class of that name is found or it is not of the expected type.
	 *
	 * @throws System.TypeException When a class of that name is found but does not compile. An error thrown by a custom
	 * type resolver that your org has set up also reaches the caller.
	 *
	 * @since 1.0
	 *
	 * @example
	 * ```apex
	 * Type classType = UTIL_System.findTypeForClassName('SCHED_DeactivateUsers', Schedulable.class);
	 * ```
	 */
	global static Type findTypeForClassName(String className, Type expectedType)
	{
		Type classType = findTypeForClassName(className);

		if(classType != null && expectedType != null && expectedType.isAssignableFrom(classType))
		{
			return classType;
		}

		return null;
	}

	/**
	 * @description Method will check that one type assignable from another; if not an exception will be raise
	 *
	 * @param expectedType The type that was expected
	 * @param actualType The type that was provided
	 *
	 * @throws TypeException if the expected is not assignable from the actual type
	 *
	 * @see Type.isAssignableFrom
	 *
	 * @example
	 * ```apex
	 * UTIL_System.assertTypeAssignable(List<Object>.class, List<String>.class);
	 * ```
	 */
	public static void assertTypeAssignable(Type expectedType, Type actualType)
	{
		if(expectedType == null || actualType == null || !expectedType.isAssignableFrom(actualType))
		{
			throw new TypeException(String.format(ERROR_TYPE_NOT_ASSIGNABLE, new List<String> {expectedType?.getName(), actualType?.getName()}));
		}
	}

	/**
	 * @description Running type of object passed in parameter.
	 *
	 * @param o The object to evaluate
	 *
	 * @return This method returns null if type is not accessible - when class is private
	 * or when it's part of anonymous script. In that case, getRunningTypeName() should be used instead.
	 *
	 * @example
	 * ```apex
	 * Type objectType = UTIL_System.getRuntimeType((Object)'Hello');
	 * ```
	 */
	public static Type getRuntimeType(Object o)
	{
		return getRuntimeType(o, 'Invalid conversion from runtime type ', ' to System.SelectOption');
	}

	/**
	 * @description Overloaded method to get the type from the Type name
	 *
	 * @param anObject The object to evaluate
	 * @param open The opening tag as response from the getRuntimeType
	 * @param close The closing tag as response from the getRuntimeType
	 *
	 * @return Running type of object passed in parameter.
	 *
	 * @example
	 * ```apex
	 * List<Object> items = new List<Object>{ 'Hello' };
	 * Type itemType = UTIL_System.getRuntimeType(items, 'List<', '>'); // String
	 * ```
	 */
	public static Type getRuntimeType(Object anObject, String open, String close)
	{
		return getTypeForClassName(getRuntimeTypeName(anObject, open, close));
	}

	/**
	 * @description This method serves to retrieve the type name of the provided object
	 *
	 * @param anObject The object to evaluate
	 *
	 * @return Name of Class of the Object provided
	 *
	 * @since 1.0
	 *
	 * @example
	 * ```apex
	 * String typeName = UTIL_System.getRuntimeTypeName((Object)'Hello'); // 'String'
	 * ```
	 */
	global static String getRuntimeTypeName(Object anObject)
	{
		return getRuntimeTypeName(anObject, 'Invalid conversion from runtime type ', ' to System.SelectOption');
	}

	/**
	 * @description Method to determine the running type of any node, this method uses assignment to SelectOption
	 * to attempt to convert the input object and subsequently extracts the type from potential error responses
	 * when performing the type conversion.
	 *
	 * @param anObject The object used in the type conversion
	 * @param open the opening tag of the type conversion
	 * @param close the closing tag of the type conversion
	 *
	 * @return A string containing the name of the class
	 */
	@SuppressWarnings('ApexUnusedDeclaration')
	@TestVisible
	private static String getRuntimeTypeName(Object anObject, String open, String close)
	{
		if(anObject == null)
		{
			LOG_Builder.build().error('NullPointerException - Input object is null').at(UTIL_System.class.getName() + '/getRuntimeTypeName').emit();
			throw new NullPointerException();
		}

		// Check Id BEFORE String - fixes issue where Id values stored in List<Object>
		// incorrectly report as String via exception message parsing.
		// LIMITATION: Strings that look like valid Salesforce IDs (15 or 18 chars) will also
		// return 'Id' due to Apex's implicit Id/String coercion. If you need to preserve
		// String type for ID-like values, use a strongly-typed List<String> instead of List<Object>.
		if(anObject instanceof Id)
		{
			return Id.class.getName();
		}

		// Common primitives - instanceof is more reliable and performant than exception parsing
		if(anObject instanceof String)
		{
			return String.class.getName();
		}
		if(anObject instanceof Boolean)
		{
			return Boolean.class.getName();
		}
		if(anObject instanceof Integer)
		{
			return Integer.class.getName();
		}
		if(anObject instanceof Long)
		{
			return Long.class.getName();
		}
		// Note: Double and Decimal are indistinguishable at runtime in Apex.
		// Both return true for `instanceof Decimal` and `instanceof Double`.
		// We use Decimal as the canonical type name for all floating-point values.
		if(anObject instanceof Decimal)
		{
			return Decimal.class.getName();
		}
		if(anObject instanceof Date)
		{
			return Date.class.getName();
		}
		if(anObject instanceof Datetime)
		{
			return Datetime.class.getName();
		}
		if(anObject instanceof Time)
		{
			return Time.class.getName();
		}
		if(anObject instanceof Blob)
		{
			return Blob.class.getName();
		}

		// SObjects - use describe for accurate type name
		// Note: List<SObject> passes instanceof SObject but cannot be cast, so exclude Lists
		if(anObject instanceof SObject && !(anObject instanceof List<Object>))
		{
			return ((SObject)anObject).getSObjectType().getDescribe().name;
		}

		// Fallback: exception parsing for Lists, Maps, Sets, and custom Apex classes
		// Use SelectOption as cast target - rare type not checked by instanceof above
		// If someone passes SelectOption (unlikely), cast succeeds and returns correct type
		// For all other types, TypeException is thrown and type extracted from message
		try
		{
			SelectOption unusedOption = (SelectOption)anObject;
			return SelectOption.class.getName();
		}
		catch(Exception ex)
		{
			return ex.getMessage().substringBetween(open, close);
		}
	}

	/**
	 * @description Will render a VF page to retrieve an API Enabled Session Id for current user
	 * To improve performance, session will be cached
	 *
	 * @return API enabled Session Id
	 *
	 * @since 1.0
	 *
	 * @example
	 * ```apex
	 * String sessionId = UTIL_System.getApiEnabledSessionId();
	 * ```
	 */
	global static String getApiEnabledSessionId()
	{
		return apiEnabledSessionId;
	}

	/**
	 * @description Will determine the current Salesforce Org Api Version
	 *
	 * @return the version in the form of "59.0"
	 *
	 * @since 1.0
	 *
	 * @example
	 * ```apex
	 * String version = UTIL_System.getOrgApiVersion(); // e.g. '65.0'
	 * ```
	 */
	global static String getOrgApiVersion()
	{
		Matcher matches = Pattern.compile('/v(\\d+\\.0)').matcher(JSON.serialize(UTIL_SObjectDescribe.getDescribe(User.SObjectType).getDescribe(), true));
		return matches.find() ? matches.group(1) : UTIL_String.EMPTY;
	}

	/**
	 * @description Tells whether the current request is an Apex integration test, the Winter '27 test type that
	 * commits its data and may call real endpoints. True only when the platform reports the request's quiddity as
	 * RUN_INTEGRATION_TESTS; false in a unit test, in production and in a request that has no session.
	 *
	 * @return True inside an Apex integration test, otherwise false.
	 */
	public static Boolean isRunningIntegrationTest()
	{
		return Request.getCurrent()?.getQuiddity() == Quiddity.RUN_INTEGRATION_TESTS;
	}

	/**
	 * @description Wraps `Flow.Interview.createInterview` with namespace-aware resolution.
	 * Salesforce's 2-arg form `createInterview(flowName, vars)` fails with
	 * `TypeException: Invalid type` when resolving managed-package flows across namespace
	 * boundaries. The 3-arg form `createInterview(namespace, flowName, vars)` makes the
	 * namespace explicit and resolves reliably in every context tested. This helper parses
	 * a `namespace__name` prefix from `flowName` if present (defaulting to empty-string
	 * namespace when no prefix is found) and delegates to the 3-arg form. Empty-string
	 * namespace is safe; literal `null` would trigger an *uncatchable*
	 * `System.UnexpectedException` on `start()`, but this helper's initialisation ensures
	 * namespace is never null.
	 *
	 * @param flowName The flow API name. May be bare (`MyFlow`) or namespace-prefixed
	 *                 (`namespace__MyFlow`).
	 * @param variables The flow input variables map.
	 *
	 * @return The constructed `Flow.Interview`.
	 *
	 * @example
	 * ```apex
	 * Flow.Interview interview = UTIL_System.createInterview('kern__MyFlow', new Map<String, Object> {'record' => account});
	 * interview.start();
	 * ```
	 */
	public static Flow.Interview createInterview(String flowName, Map<String, Object> variables)
	{
		String namespace = UTIL_String.EMPTY;
		String resolvedFlowName = flowName;
		if(flowName?.contains(UTIL_String.DOUBLE_UNDERSCORE) == true)
		{
			Integer prefixEnd = flowName.indexOf(UTIL_String.DOUBLE_UNDERSCORE);
			namespace = flowName.substring(0, prefixEnd);
			resolvedFlowName = flowName.substring(prefixEnd + 2);
		}
		return Flow.Interview.createInterview(namespace, resolvedFlowName, variables);
	}
}