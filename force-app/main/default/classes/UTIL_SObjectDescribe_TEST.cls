// SPDX-License-Identifier: BSD-3-Clause
/**
 * Copyright (c), FinancialForce.com, inc
 * All rights reserved.
 *
 * Redistribution and use in source and binary forms, with or without modification,
 * are permitted provided that the following conditions are met:
 *
 * - Redistributions of source code must retain the above copyright notice,
 * this list of conditions and the following disclaimer.
 * - Redistributions in binary form must reproduce the above copyright notice,
 * this list of conditions and the following disclaimer in the documentation
 * and/or other materials provided with the distribution.
 * - Neither the name of the FinancialForce.com, inc nor the names of its contributors
 * may be used to endorse or promote products derived from this software without
 * specific prior written permission.
 *
 * THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES
 * OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL
 * THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL,
 * EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY
 * OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
 * ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
 *
 * This class adapted from https://github.com/capeterson/Apex-Util
 * Used under a BSD license: https://github.com/capeterson/Apex-Util/blob/master/LICENSE
 */

/**
 * @description Test the behaviour of the associated utility class
 *
 * @see UTIL_SObjectDescribe
 *
 * @author Jason van Beukering
 *
 * @group Utilities
 *
 * @date February 2026, December 2026
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs,PMD.CyclomaticComplexity,PMD.NcssTypeCount')
@IsTest(seeAllData=false isParallel=true)
private class UTIL_SObjectDescribe_TEST
{
	/**
	 * @description Assertion message for key set containment checks
	 */
	private static final String MSG_CONTAINS_KEY = 'Key set should contain expected value';
	/**
	 * @description Assertion message for cache miss / different instance checks
	 */
	private static final String MSG_DIFFERENT_INSTANCE = 'Should return a different instance';
	/**
	 * @description Assertion message for field equality checks
	 */
	private static final String MSG_FIELD_EQUALITY = 'Field should match expected';
	/**
	 * @description Assertion message for incorrect object name
	 */
	private static final String MSG_INCORRECT_OBJECT_NAME = 'Incorrect Object Name';
	/**
	 * @description The name of the standard object Location, which is also the name of a system Apex type
	 */
	private static final String LOCATION_OBJECT_NAME = 'Location';
	/**
	 * @description Assertion message for incorrect object type
	 */
	private static final String MSG_INCORRECT_OBJECT_TYPE = 'Incorrect Object Type';
	/**
	 * @description Assertion message for an org that does not have the standard object Location
	 */
	private static final String MSG_LOCATION_OBJECT_MISSING = 'Expected this org to have the Location object';
	/**
	 * @description Assertion message for empty field results
	 */
	private static final String MSG_NO_FIELDS_RETURNED = 'No fields returned';
	/**
	 * @description Assertion message for a name that is not the name of an object
	 */
	private static final String MSG_NOT_AN_OBJECT = 'Expected no object for a name that is not an object';
	/**
	 * @description Assertion message for non-empty map checks
	 */
	private static final String MSG_NOT_EMPTY = 'Map should not be empty';
	/**
	 * @description Assertion message for expected null results
	 */
	private static final String MSG_NULL_RESULT = 'Result should be null';
	/**
	 * @description Assertion message for cache hit / same instance checks
	 */
	private static final String MSG_SAME_INSTANCE = 'Should return the same cached instance';
	/**
	 * @description Assertion message for size equality checks
	 */
	private static final String MSG_SIZE_EQUALITY = 'Sizes should be equal';
	/**
	 * @description Assertion message for SObject type equality checks
	 */
	private static final String MSG_SOBJECT_TYPE = 'SObject type should match expected';
	/**
	 * @description The name of a system type that is not an object, and that is also found with "Schema." in front of it
	 */
	private static final String SYSTEM_TYPE_NAME_IN_SCHEMA = 'SObjectType';
	/**
	 * @description Developer name of the master record type, which is available to every user on every
	 * object in any org — the one record type a managed-package test can assert availability of without
	 * depending on subscriber profile/permission-set assignment (packaged record-type visibilities do
	 * not propagate to a subscriber org on install).
	 */
	private static final String RT_MASTER = 'Master';
	/**
	 * @description Assertion message for value equality checks
	 */
	private static final String MSG_VALUE_EQUALITY = 'Values should match expected';
	/**
	 * @description The object permission that lets a user read Foobar__c records and nothing more.
	 */
	private static final List<SObjectField> READ_ONLY_PERMISSIONS = new List<SObjectField> {ObjectPermissions.PermissionsRead};
	/**
	 * @description The relationship name of the Foobar__c lookup to another Foobar__c record, such as Lookup__r.
	 */
	private static final String LOOKUP_RELATIONSHIP_NAME = Foobar__c.Lookup__c.getDescribe().getRelationshipName();
	/**
	 * @description The relationship name of the owner of a Foobar__c record. SOQL reads the owner through the shared
	 * Name record, because the owner can be a user or a queue.
	 */
	private static final String OWNER_RELATIONSHIP_NAME = Foobar__c.OwnerId.getDescribe().getRelationshipName();
	/**
	 * @description A field name that no object has.
	 */
	private static final String UNKNOWN_FIELD_NAME = UTIL_Random.randomName() + UTIL_SObjectDescribe.CUSTOM_FIELD_SUFFIX;
	/**
	 * @description A relationship name that no object has.
	 */
	private static final String UNKNOWN_RELATIONSHIP_NAME = UTIL_Random.randomName() + UTIL_SObjectDescribe.RELATIONSHIP_SUFFIX;
	/**
	 * @description An object name, shaped like the name of a custom object, that finds no object in the org.
	 */
	private static final String UNKNOWN_OBJECT_NAME = UTIL_Random.randomName() + UTIL_SObjectDescribe.CUSTOM_FIELD_SUFFIX;
	/**
	 * @description The name of the Alias field of a user. The Name record and User have a field of this name; Group,
	 * the other object an owner can be, does not.
	 */
	private static final String ALIAS_FIELD_NAME = User.Alias.getDescribe().getName();
	/**
	 * @description The object permissions that let a user read, create, edit and delete Foobar__c records.
	 */
	private static final List<SObjectField> FULL_PERMISSIONS = new List<SObjectField>
	{
			ObjectPermissions.PermissionsRead,
			ObjectPermissions.PermissionsCreate,
			ObjectPermissions.PermissionsEdit,
			ObjectPermissions.PermissionsDelete
	};
	/**
	 * @description True once the constructor of the test class ConstructorRecorder has run in this transaction.
	 */
	private static Boolean hasRecorderConstructorRun = false;
	/**
	 * @description Tests various ways of getting a Foobar__c describe
	 *
	 * @see UTIL_SObjectDescribe.getDescribe
	 */
	@IsTest
	private static void foobarDescribes()
	{
		String objectName = UTIL_SObjectDescribe.getObjectNameFromType(Foobar__c.SObjectType);
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(objectName);
		UTIL_SObjectDescribe foobarDescribe2 = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);
		UTIL_SObjectDescribe foobarDescribe3 = UTIL_SObjectDescribe.getDescribe(SObjectType.Foobar__c);
		Assert.areEqual(objectName, foobarDescribe.getDescribe().name, 'Describe name should match');
		Assert.isTrue(foobarDescribe === foobarDescribe2 && foobarDescribe2 === foobarDescribe3, MSG_SAME_INSTANCE);
	}

	/**
	 * @description Tests field describe functionality
	 *
	 * @see UTIL_SObjectDescribe.getFieldsMap
	 */
	@IsTest
	private static void fieldDescribe()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);
		Map<String, SObjectField> fieldMap;
		for(Integer i = 0; i < 10; i++)
		{
			fieldMap = foobarDescribe.getFieldsMap();
		}

		Assert.isFalse(fieldMap.isEmpty(), MSG_NOT_EMPTY);
		Assert.areEqual(Foobar__c.SObjectType, foobarDescribe.getSObjectType(), MSG_SOBJECT_TYPE);
	}

	/**
	 * @description Tests field map behavior with namespaces
	 *
	 * @see UTIL_SObjectDescribe.FieldsMap
	 */
	@IsTest
	private static void fieldMap()
	{
		String fakeNamespace = 'ns_test';
		Map<String, SObjectField> mockFieldMap = new Map<String, SObjectField>
		{
				'name__c' => Foobar__c.Name,
				fakeNamespace + '__name__c' => Foobar__c.Text__c,
				fakeNamespace + '__otherField__c' => Foobar__c.Email__c,
				'createdDate' => Foobar__c.CreatedDate
		};
		UTIL_SObjectDescribe.FieldsMap fields = new UTIL_SObjectDescribe.FieldsMap(mockFieldMap);
		fields.currentNamespace = fakeNamespace;
		fields.namespacePrefix = fakeNamespace + UTIL_String.DOUBLE_UNDERSCORE;
		Assert.isTrue(fields.containsKey('name__c'), MSG_CONTAINS_KEY);
		Assert.isTrue(fields.containsKey(fakeNamespace.toUpperCase() + '__nAMe__c'), MSG_CONTAINS_KEY);
		Assert.isTrue(fields.get('NAme__c') === fields.get(fakeNamespace + '__namE__c'), MSG_SAME_INSTANCE);

		Assert.isFalse(fields.keySet(false).contains('otherField__c'), 'Key set should not contain unnamespaced field');
		Assert.isTrue(fields.keySet(false).contains(fakeNamespace + '__otherField__c'), MSG_CONTAINS_KEY);

		Assert.isTrue(fields.keySet(true).contains('otherField__c'), MSG_CONTAINS_KEY);
		Assert.isFalse(fields.keySet(true).contains(fakeNamespace + '__otherField__c'), 'Key set should not contain namespaced field');

		fields.currentNamespace = 'someOtherNamespace';
		fields.namespacePrefix = 'someOtherNamespace' + UTIL_String.DOUBLE_UNDERSCORE;
		Assert.areNotEqual(fields.get('name__C'), fields.get(fakeNamespace.capitalize() + '__nAme__c'), MSG_DIFFERENT_INSTANCE);
	}

	/**
	 * @description Tests field set describe functionality
	 *
	 * @see UTIL_SObjectDescribe.getFieldSetsMap
	 */
	@IsTest
	private static void fieldSetDescribe()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);
		Map<String, FieldSet> fieldSetMap;
		for(Integer i = 0; i < 10; i++)
		{
			fieldSetMap = foobarDescribe.getFieldSetsMap();
		}

		Assert.isFalse(fieldSetMap.isEmpty(), MSG_NOT_EMPTY);
	}

	/**
	 * @description Tests cache flush functionality
	 *
	 * @see UTIL_SObjectDescribe.flushCache
	 */
	@IsTest
	private static void flushCache()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);
		UTIL_SObjectDescribe.flushCache();
		UTIL_SObjectDescribe foobarDescribe2 = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);
		Assert.areNotEqual(foobarDescribe, foobarDescribe2, MSG_DIFFERENT_INSTANCE);
	}

	/**
	 * @description Tests handling of bad input for describe methods
	 *
	 * @see UTIL_SObjectDescribe.getDescribe
	 */
	@IsTest
	private static void getDescribeBadInput()
	{
		String nullString = null;
		SObjectType nullSObjectType = null;
		DescribeSObjectResult nullDescribeResult = null;
		SObject nullSObjectRecord = null;
		Assert.isNull(UTIL_SObjectDescribe.getDescribe(nullString), MSG_NULL_RESULT);
		Assert.isNull(UTIL_SObjectDescribe.getDescribe(UTIL_String.EMPTY), MSG_NULL_RESULT);
		Assert.isNull(UTIL_SObjectDescribe.getDescribe(' '), MSG_NULL_RESULT);
		Assert.isNull(UTIL_SObjectDescribe.getDescribe(nullSObjectType), MSG_NULL_RESULT);
		Assert.isNull(UTIL_SObjectDescribe.getDescribe(nullDescribeResult), MSG_NULL_RESULT);
		Assert.isNull(UTIL_SObjectDescribe.getDescribe(nullSObjectRecord), MSG_NULL_RESULT);
	}

	/**
	 * @description Tests that a platform event and a custom metadata type are found by name, in any letter case. The
	 * stored describes are cleared after each name is taken, so each lookup finds the object from its name alone.
	 *
	 * @see UTIL_SObjectDescribe.getDescribe
	 * @see UTIL_SObjectDescribe.getSObjectTypeByName
	 */
	@IsTest
	private static void shouldFindPlatformEventAndCustomMetadataTypeByName()
	{
		List<SObjectType> objectTypes = new List<SObjectType> {LogEntryEvent__e.SObjectType, FeatureFlag__mdt.SObjectType};

		for(SObjectType objectType : objectTypes)
		{
			String objectName = UTIL_SObjectDescribe.getObjectNameFromType(objectType);
			UTIL_SObjectDescribe.flushCache();
			Assert.areEqual(objectType, UTIL_SObjectDescribe.getDescribe(objectName)?.getSObjectType(), 'Expected the describe of ' + objectName);
			UTIL_SObjectDescribe.flushCache();
			Assert.areEqual(objectType, UTIL_SObjectDescribe.getSObjectTypeByName(objectName.toUpperCase()), 'Expected ' + objectName + ' in capital letters');
		}
	}

	/**
	 * @description Tests that the standard object Location is found by its name. Location is also the name of a system
	 * Apex type, so the lookup must still find the object. The test takes the object from the list of all objects while
	 * it runs, so that the package does not depend on an object that some orgs may not have. The stored describes are
	 * cleared after the name is taken, so each lookup finds the object from its name alone.
	 *
	 * @see UTIL_SObjectDescribe.getDescribe
	 * @see UTIL_SObjectDescribe.getSObjectTypeByName
	 */
	@IsTest
	private static void shouldFindObjectWhoseNameIsAlsoSystemTypeName()
	{
		SObjectType locationType = Schema.getGlobalDescribe().get(LOCATION_OBJECT_NAME);
		Assert.isNotNull(locationType, MSG_LOCATION_OBJECT_MISSING);
		String objectName = UTIL_SObjectDescribe.getObjectNameFromType(locationType);

		UTIL_SObjectDescribe.flushCache();
		UTIL_SObjectDescribe describeResult = UTIL_SObjectDescribe.getDescribe(objectName);
		UTIL_SObjectDescribe.flushCache();
		SObjectType typeResult = UTIL_SObjectDescribe.getSObjectTypeByName(objectName);

		Assert.areEqual(locationType, describeResult?.getSObjectType(), 'Expected the describe of the Location object');
		Assert.areEqual(locationType, typeResult, 'Expected the Location object to be found by its name');
	}

	/**
	 * @description Tests that the name of an Apex class that can be created without arguments finds no object.
	 *
	 * @see UTIL_SObjectDescribe.getDescribe
	 * @see UTIL_SObjectDescribe.getSObjectTypeByName
	 */
	@IsTest
	private static void shouldReturnNullForNameOfClassWithConstructorWithoutArguments()
	{
		String className = UTIL_String.class.getName();

		Assert.isNull(UTIL_SObjectDescribe.getDescribe(className), MSG_NOT_AN_OBJECT);
		Assert.isNull(UTIL_SObjectDescribe.getSObjectTypeByName(className), MSG_NOT_AN_OBJECT);
	}

	/**
	 * @description Tests that a lookup by the name of an Apex class does not create an instance of that class: the
	 * constructor of the test class below records each time it runs.
	 *
	 * @see UTIL_SObjectDescribe.getDescribe
	 */
	@IsTest
	private static void shouldNotCreateClassWhenLookingUpItsName()
	{
		String className = ConstructorRecorder.class.getName();
		Assert.isNotNull(Type.forName(className), 'Expected the type lookup to find the test class ' + className);

		UTIL_SObjectDescribe result = UTIL_SObjectDescribe.getDescribe(className);

		Assert.isNull(result, MSG_NOT_AN_OBJECT);
		Assert.isFalse(hasRecorderConstructorRun, 'Expected the lookup not to create an instance of the class');
	}

	/**
	 * @description Tests that the name of an Apex class that cannot be created without arguments finds no object.
	 *
	 * @see UTIL_SObjectDescribe.getDescribe
	 * @see UTIL_SObjectDescribe.getSObjectTypeByName
	 */
	@IsTest
	private static void shouldReturnNullForNameOfClassThatNeedsConstructorArguments()
	{
		String className = UTIL_FormulaFilter.class.getName();

		Assert.isNull(UTIL_SObjectDescribe.getDescribe(className), MSG_NOT_AN_OBJECT);
		Assert.isNull(UTIL_SObjectDescribe.getSObjectTypeByName(className), MSG_NOT_AN_OBJECT);
	}

	/**
	 * @description Tests that the name of a system type that is not an object, such as String, finds no object.
	 *
	 * @see UTIL_SObjectDescribe.getDescribe
	 * @see UTIL_SObjectDescribe.getSObjectTypeByName
	 */
	@IsTest
	private static void shouldReturnNullForNameOfSystemTypeThatIsNotAnObject()
	{
		String typeName = String.class.getName();

		Assert.isNull(UTIL_SObjectDescribe.getDescribe(typeName), MSG_NOT_AN_OBJECT);
		Assert.isNull(UTIL_SObjectDescribe.getSObjectTypeByName(typeName), MSG_NOT_AN_OBJECT);
	}

	/**
	 * @description Tests that the name SObjectType finds no object. The name finds a system type that is not an object,
	 * and the same name with "Schema." in front also finds a type that is not an object. The second type must be checked
	 * too, so the answer is still no object.
	 *
	 * @see UTIL_SObjectDescribe.getDescribe
	 * @see UTIL_SObjectDescribe.getSObjectTypeByName
	 */
	@IsTest
	private static void shouldReturnNullWhenNameWithSchemaInFrontIsNotAnObject()
	{
		Assert.isNull(UTIL_SObjectDescribe.getDescribe(SYSTEM_TYPE_NAME_IN_SCHEMA), MSG_NOT_AN_OBJECT);
		Assert.isNull(UTIL_SObjectDescribe.getSObjectTypeByName(SYSTEM_TYPE_NAME_IN_SCHEMA), MSG_NOT_AN_OBJECT);
	}

	/**
	 * @description Tests that the name SObject finds no object. SObject is the type that every record shares. It is not
	 * an object itself.
	 *
	 * @see UTIL_SObjectDescribe.getDescribe
	 * @see UTIL_SObjectDescribe.getSObjectTypeByName
	 */
	@IsTest
	private static void shouldReturnNullForSObjectTypeName()
	{
		String typeName = SObject.class.getName();

		Assert.isNull(UTIL_SObjectDescribe.getDescribe(typeName), MSG_NOT_AN_OBJECT);
		Assert.isNull(UTIL_SObjectDescribe.getSObjectTypeByName(typeName), MSG_NOT_AN_OBJECT);
	}

	/**
	 * @description Tests that the name AggregateResult, the type of a row from a query that groups records, is found.
	 *
	 * @see UTIL_SObjectDescribe.getDescribe
	 * @see UTIL_SObjectDescribe.getSObjectTypeByName
	 */
	@IsTest
	private static void shouldFindAggregateResultByName()
	{
		String typeName = AggregateResult.class.getName();

		SObjectType result = UTIL_SObjectDescribe.getSObjectTypeByName(typeName);

		Assert.isNotNull(result, 'Expected AggregateResult to be found');
		Assert.areEqual(typeName, UTIL_SObjectDescribe.getObjectNameFromType(result), 'Expected the type found to be AggregateResult');
	}

	/**
	 * @description Tests global describe map behavior with namespaces.
	 * Uses package-internal object types for namespace resolution testing.
	 *
	 * @see UTIL_SObjectDescribe.GlobalDescribeMap
	 */
	@IsTest
	private static void globalDescribeMap()
	{
		String fakeNamespace = 'ns_test';
		Map<String, SObjectType> mockSObjectTypeMap = new Map<String, SObjectType>
		{
				'name__c' => Foobar__c.SObjectType,
				fakeNamespace + '__name__c' => TriggerSetting__mdt.SObjectType,
				'createdDate' => TriggerAction__mdt.SObjectType
		};
		UTIL_SObjectDescribe.GlobalDescribeMap globalDescribe = new UTIL_SObjectDescribe.GlobalDescribeMap(mockSObjectTypeMap);
		globalDescribe.currentNamespace = fakeNamespace;
		globalDescribe.namespacePrefix = fakeNamespace + UTIL_String.DOUBLE_UNDERSCORE;
		Assert.isTrue(globalDescribe.containsKey('name__c'), MSG_CONTAINS_KEY);
		Assert.isTrue(globalDescribe.containsKey(fakeNamespace + '__name__c'), MSG_CONTAINS_KEY);
		Assert.isTrue(globalDescribe.get('name__c') === globalDescribe.get(fakeNamespace + '__name__c'), MSG_SAME_INSTANCE);

		globalDescribe.currentNamespace = 'someOtherNamespace';
		globalDescribe.namespacePrefix = 'someOtherNamespace' + UTIL_String.DOUBLE_UNDERSCORE;
		Assert.areNotEqual(globalDescribe.get('name__c'), globalDescribe.get(fakeNamespace + '__name__c'), MSG_DIFFERENT_INSTANCE);
	}

	/**
	 * @description Tests the isPersonAccountEnabled method
	 *
	 * @see UTIL_SObjectDescribe.isPersonAccountEnabled
	 */
	@IsTest
	private static void isPersonAccountEnabled()
	{
		Boolean isPersonAccountEnabled = UTIL_SObjectDescribe.getDescribe(Account.SObjectType).getField(UTIL_SObjectDescribe.FIELD_IS_PERSON_ACCOUNT) != null;

		Test.startTest();

		Boolean isPersonAccountEnabledUsingMethod = UTIL_SObjectDescribe.isPersonAccountEnabled();

		Test.stopTest();

		Assert.areEqual(isPersonAccountEnabled, isPersonAccountEnabledUsingMethod, MSG_VALUE_EQUALITY);
	}

	/**
	 * @description Tests namespace attribute map functionality
	 *
	 * @see UTIL_SObjectDescribe.getGlobalDescribe
	 * @see UTIL_SObjectDescribe.getFields
	 */
	@IsTest
	private static void namespaceAttributeMap()
	{
		UTIL_SObjectDescribe.GlobalDescribeMap globalDescribe = UTIL_SObjectDescribe.getGlobalDescribe();

		Map<String, SObjectType> globalDescribeMap = Schema.getGlobalDescribe();

		Assert.areEqual(globalDescribeMap.size(), globalDescribe.size(), MSG_SIZE_EQUALITY);

		String foobarObjectName = UTIL_SObjectDescribe.getObjectNameFromType(Foobar__c.SObjectType);
		SObjectType foobarSObjectType = globalDescribe.get(foobarObjectName);
		Assert.areEqual(Foobar__c.SObjectType, foobarSObjectType, MSG_SOBJECT_TYPE);
		Assert.areEqual(Schema.getGlobalDescribe().size(), globalDescribe.size(), MSG_SIZE_EQUALITY);

		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(foobarSObjectType);
		UTIL_SObjectDescribe.FieldsMap fields = foobarDescribe.getFields();
		Assert.isTrue(fields.keySet().containsAll(foobarDescribe.getFieldsMap().keySet()), MSG_CONTAINS_KEY);

		Assert.areEqual(Foobar__c.Name, fields.get(SEL_Foobar.FIELD_NAME), MSG_FIELD_EQUALITY);
		Assert.areEqual(SObjectType.Foobar__c.fields.getMap().size(), fields.size(), MSG_SIZE_EQUALITY);

		Assert.isNull(fields.get(null), MSG_NULL_RESULT);
		Assert.isNull(fields.get(UTIL_String.EMPTY), MSG_NULL_RESULT);
	}

	/**
	 * @description Tests raw global describe functionality
	 *
	 * @see UTIL_SObjectDescribe.getRawGlobalDescribe
	 */
	@IsTest
	private static void rawGlobalDescribeCheck()
	{
		Map<String, SObjectType> systemGlobalDescribe = Schema.getGlobalDescribe();
		UTIL_SObjectDescribe.flushCache();
		Map<String, SObjectType> cachedGlobalDescribe = UTIL_SObjectDescribe.getRawGlobalDescribe();
		Assert.areEqual(systemGlobalDescribe.size(), cachedGlobalDescribe.size(), MSG_SIZE_EQUALITY);
	}

	/**
	 * @description Tests getting the name field for Foobar__c
	 *
	 * @see UTIL_SObjectDescribe.getNameField
	 */
	@IsTest
	private static void simpleFoobarGetNameField()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);
		SObjectField nameField = foobarDescribe.getNameField();
		Assert.areEqual(SEL_Foobar.FIELD_NAME, nameField.getDescribe().name, MSG_FIELD_EQUALITY);
	}

	/**
	 * @description Tests values in the global describe
	 *
	 * @see UTIL_SObjectDescribe.getGlobalDescribe
	 */
	@IsTest
	private static void valuesCheck()
	{
		Map<String, SObjectType> systemGlobalDescribe = Schema.getGlobalDescribe();
		UTIL_SObjectDescribe.flushCache();
		UTIL_SObjectDescribe.GlobalDescribeMap cachedGlobalDescribe = UTIL_SObjectDescribe.getGlobalDescribe();
		Assert.areEqual(systemGlobalDescribe.values().size(), cachedGlobalDescribe.values().size(), MSG_SIZE_EQUALITY);
	}

	/**
	 * @description Tests that Object Name is retrieved from type
	 *
	 * @see UTIL_SObjectDescribe.getObjectNameFromType
	 */
	@IsTest
	private static void getObjectNameFromType()
	{
		final String objectName = Foobar__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).name;

		Test.startTest();

		String objectNameFromType = UTIL_SObjectDescribe.getObjectNameFromType(Foobar__c.SObjectType);

		Test.stopTest();

		Assert.areEqual(objectName, objectNameFromType, MSG_VALUE_EQUALITY);
	}

	/**
	 * @description Tests that Object Name is retrieved from type, where the type is null
	 *
	 * @see UTIL_SObjectDescribe.getObjectNameFromType
	 */
	@IsTest
	private static void getObjectNameFromNullType()
	{
		Test.startTest();

		String objectNameFromType = UTIL_SObjectDescribe.getObjectNameFromType(null);

		Test.stopTest();

		Assert.isNull(objectNameFromType, MSG_NULL_RESULT);
	}

	/**
	 * @description Tests getFieldDescribe returns correct DescribeFieldResult for valid field name
	 *
	 * @see UTIL_SObjectDescribe.getFieldDescribe
	 */
	@IsTest
	private static void getFieldDescribeByStringReturnsDescribe()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Test.startTest();

		DescribeFieldResult fieldDescribe = foobarDescribe.getFieldDescribe(SEL_Foobar.FIELD_NAME);

		Test.stopTest();

		Assert.isNotNull(fieldDescribe, 'DescribeFieldResult should not be null');
		Assert.areEqual(SEL_Foobar.FIELD_NAME, fieldDescribe.name, 'Field name should match');
	}

	/**
	 * @description Tests getFieldDescribe returns null for blank or invalid field names
	 *
	 * @see UTIL_SObjectDescribe.getFieldDescribe
	 */
	@IsTest
	private static void getFieldDescribeByStringReturnsNullForInvalid()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Test.startTest();

		DescribeFieldResult nullResult = foobarDescribe.getFieldDescribe((String)null);
		DescribeFieldResult emptyResult = foobarDescribe.getFieldDescribe(UTIL_String.EMPTY);
		DescribeFieldResult blankResult = foobarDescribe.getFieldDescribe(UTIL_String.SPACE);
		DescribeFieldResult invalidResult = foobarDescribe.getFieldDescribe('NonExistentField__c');

		Test.stopTest();

		Assert.isNull(nullResult, MSG_NULL_RESULT);
		Assert.isNull(emptyResult, MSG_NULL_RESULT);
		Assert.isNull(blankResult, MSG_NULL_RESULT);
		Assert.isNull(invalidResult, MSG_NULL_RESULT);
	}

	/**
	 * @description Tests getFieldDescribe caches results for subsequent calls
	 *
	 * @see UTIL_SObjectDescribe.getFieldDescribe
	 */
	@IsTest
	private static void getFieldDescribeByStringCachesResult()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Test.startTest();

		DescribeFieldResult firstCall = foobarDescribe.getFieldDescribe(SEL_Foobar.FIELD_NAME);
		DescribeFieldResult secondCall = foobarDescribe.getFieldDescribe(SEL_Foobar.FIELD_NAME.toLowerCase());
		DescribeFieldResult thirdCall = foobarDescribe.getFieldDescribe(SEL_Foobar.FIELD_NAME.toUpperCase());

		Test.stopTest();

		Assert.isTrue(firstCall === secondCall, MSG_SAME_INSTANCE);
		Assert.isTrue(secondCall === thirdCall, MSG_SAME_INSTANCE);
	}

	/**
	 * @description Tests getFieldDescribe with SObjectField token returns correct DescribeFieldResult
	 *
	 * @see UTIL_SObjectDescribe.getFieldDescribe
	 */
	@IsTest
	private static void getFieldDescribeBySObjectFieldReturnsDescribe()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Test.startTest();

		DescribeFieldResult fieldDescribe = foobarDescribe.getFieldDescribe(Foobar__c.Name);

		Test.stopTest();

		Assert.isNotNull(fieldDescribe, 'DescribeFieldResult should not be null');
		Assert.areEqual(SEL_Foobar.FIELD_NAME, fieldDescribe.name, 'Field name should match');
	}

	/**
	 * @description Tests getFieldDescribe with SObjectField returns null for null field
	 *
	 * @see UTIL_SObjectDescribe.getFieldDescribe
	 */
	@IsTest
	private static void getFieldDescribeBySObjectFieldReturnsNullForNull()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);
		SObjectField nullField = null;

		Test.startTest();

		DescribeFieldResult result = foobarDescribe.getFieldDescribe(nullField);

		Test.stopTest();

		Assert.isNull(result, MSG_NULL_RESULT);
	}

	/**
	 * @description Tests getFieldDescribe with SObjectField caches and shares results with string version
	 *
	 * @see UTIL_SObjectDescribe.getFieldDescribe
	 */
	@IsTest
	private static void getFieldDescribeBySObjectFieldCachesResult()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Test.startTest();

		DescribeFieldResult fromToken = foobarDescribe.getFieldDescribe(Foobar__c.Name);
		DescribeFieldResult fromString = foobarDescribe.getFieldDescribe(SEL_Foobar.FIELD_NAME);

		Test.stopTest();

		Assert.isTrue(fromToken === fromString, MSG_SAME_INSTANCE);
	}

	/**
	 * @description Tests static getCachedFieldName returns correct field name for valid SObjectField
	 *
	 * @see UTIL_SObjectDescribe.getCachedFieldName
	 */
	@IsTest
	private static void getCachedFieldNameReturnsName()
	{
		Test.startTest();

		String fieldName = UTIL_SObjectDescribe.getCachedFieldName(Foobar__c.Name);

		Test.stopTest();

		Assert.areEqual(SEL_Foobar.FIELD_NAME, fieldName, 'Field name should match');
	}

	/**
	 * @description Tests static getCachedFieldName returns null for null SObjectField
	 *
	 * @see UTIL_SObjectDescribe.getCachedFieldName
	 */
	@IsTest
	private static void getCachedFieldNameReturnsNullForNull()
	{
		SObjectField nullField = null;

		Test.startTest();

		String result = UTIL_SObjectDescribe.getCachedFieldName(nullField);

		Test.stopTest();

		Assert.isNull(result, MSG_NULL_RESULT);
	}

	/**
	 * @description Tests instance getFieldName with SObjectField returns correct field name
	 *
	 * @see UTIL_SObjectDescribe.getFieldName
	 */
	@IsTest
	private static void getFieldNameBySObjectFieldReturnsName()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Test.startTest();

		String fieldName = foobarDescribe.getFieldName(Foobar__c.Name);

		Test.stopTest();

		Assert.areEqual(SEL_Foobar.FIELD_NAME, fieldName, 'Field name should match');
	}

	/**
	 * @description Tests instance getFieldName with SObjectField returns null for null field
	 *
	 * @see UTIL_SObjectDescribe.getFieldName
	 */
	@IsTest
	private static void getFieldNameBySObjectFieldReturnsNullForNull()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);
		SObjectField nullField = null;

		Test.startTest();

		String result = foobarDescribe.getFieldName(nullField);

		Test.stopTest();

		Assert.isNull(result, MSG_NULL_RESULT);
	}

	/**
	 * @description Tests that instance getFieldName shares cache with static getCachedFieldName
	 *
	 * @see UTIL_SObjectDescribe.getFieldName
	 * @see UTIL_SObjectDescribe.getCachedFieldName
	 */
	@IsTest
	private static void getFieldNameSharesCacheWithStatic()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Test.startTest();

		String fromInstance = foobarDescribe.getFieldName(Foobar__c.Name);
		String fromStatic = UTIL_SObjectDescribe.getCachedFieldName(Foobar__c.Name);

		Test.stopTest();

		Assert.areEqual(fromInstance, fromStatic, 'Both methods should return the same field name');
	}

	/**
	 * @description Tests getQueryableFieldNames returns set of selectable fields
	 *
	 * @see UTIL_SObjectDescribe.getQueryableFieldNames
	 */
	@IsTest
	private static void getQueryableFieldNamesReturnsSelectableFields()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Test.startTest();

		Set<String> queryableFields = foobarDescribe.getQueryableFieldNames();

		Test.stopTest();

		Assert.isFalse(queryableFields.isEmpty(), MSG_NOT_EMPTY);
		Assert.isTrue(queryableFields.contains(SEL_Foobar.FIELD_NAME), 'Should contain Name field');
		Assert.isFalse(queryableFields.contains('Id'), 'Should not contain Id field');
		Assert.isFalse(queryableFields.contains('IsDeleted'), 'Should not contain IsDeleted field');
	}

	/**
	 * @description Tests getQueryableFieldNames returns clone to prevent modification
	 *
	 * @see UTIL_SObjectDescribe.getQueryableFieldNames
	 */
	@IsTest
	private static void getQueryableFieldNamesReturnsClone()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Test.startTest();

		Set<String> firstCall = foobarDescribe.getQueryableFieldNames();
		Integer originalSize = firstCall.size();
		firstCall.add('FakeField__c');
		Set<String> secondCall = foobarDescribe.getQueryableFieldNames();

		Test.stopTest();

		Assert.areEqual(originalSize, secondCall.size(), 'Original cache should not be modified');
	}

	/**
	 * @description Tests getTraversableReferenceFields returns safe lookup fields
	 *
	 * @see UTIL_SObjectDescribe.getTraversableReferenceFields
	 */
	@IsTest
	private static void getTraversableReferenceFieldsExcludesSystemFields()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Test.startTest();

		Set<String> traversableFields = foobarDescribe.getTraversableReferenceFields();

		Test.stopTest();

		Assert.isFalse(traversableFields.contains(SEL_Foobar.FIELD_CREATED_BY_ID.toLowerCase()), 'Should not contain CreatedById');
		Assert.isFalse(traversableFields.contains(SEL_Foobar.FIELD_LAST_MODIFIED_BY_ID.toLowerCase()), 'Should not contain LastModifiedById');
		Assert.isFalse(traversableFields.contains(SEL_Foobar.FIELD_OWNER_ID.toLowerCase()), 'Should not contain OwnerId');
	}

	/**
	 * @description Tests getTraversableReferenceFields includes business lookups
	 *
	 * @see UTIL_SObjectDescribe.getTraversableReferenceFields
	 */
	@IsTest
	private static void getTraversableReferenceFieldsIncludesBusinessLookups()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Test.startTest();

		Set<String> traversableFields = foobarDescribe.getTraversableReferenceFields();

		Test.stopTest();

		Assert.isTrue(traversableFields.contains(SEL_Foobar.FIELD_LOOKUP.toLowerCase()), 'Should contain Lookup__c');
	}

	/**
	 * @description Tests getCreatableRequiredFields returns fields required for insert.
	 * Validates method execution without asserting specific fields since object configurations vary.
	 *
	 * @see UTIL_SObjectDescribe.getCreatableRequiredFields
	 */
	@IsTest
	private static void getCreatableRequiredFieldsReturnsRequiredFields()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Test.startTest();

		Set<String> requiredFields = foobarDescribe.getCreatableRequiredFields();

		Test.stopTest();

		Assert.isNotNull(requiredFields, 'Should return non-null set');
		for(String fieldName : requiredFields)
		{
			UTIL_SObjectDescribe.FieldMetadata metadata = foobarDescribe.getFieldMetadata(fieldName);
			Assert.isTrue(metadata.isCreatableRequired, 'All returned fields should be creatable required');
		}
	}

	/**
	 * @description Tests getRelationshipFieldMap returns field-to-relationship mapping
	 *
	 * @see UTIL_SObjectDescribe.getRelationshipFieldMap
	 */
	@IsTest
	private static void getRelationshipFieldMapReturnsMapping()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Test.startTest();

		Map<String, String> relationshipMap = foobarDescribe.getRelationshipFieldMap();

		Test.stopTest();

		Assert.isFalse(relationshipMap.isEmpty(), MSG_NOT_EMPTY);
		Assert.areEqual(SEL_Foobar.RELATIONSHIP_LOOKUP.toLowerCase(), relationshipMap.get(SEL_Foobar.FIELD_LOOKUP.toLowerCase()), 'Lookup__c should map to Lookup relationship');
	}

	/**
	 * @description Tests getReferenceFieldMap returns relationship-to-field mapping
	 *
	 * @see UTIL_SObjectDescribe.getReferenceFieldMap
	 */
	@IsTest
	private static void getReferenceFieldMapReturnsMapping()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Test.startTest();

		Map<String, SObjectField> referenceMap = foobarDescribe.getReferenceFieldMap();

		Test.stopTest();

		Assert.isFalse(referenceMap.isEmpty(), MSG_NOT_EMPTY);
		Assert.areEqual(Foobar__c.Lookup__c, referenceMap.get(SEL_Foobar.RELATIONSHIP_LOOKUP), 'Lookup relationship should map to Lookup__c field');
	}

	/**
	 * @description Tests getFieldMetadataMap returns metadata for all fields
	 *
	 * @see UTIL_SObjectDescribe.getFieldMetadataMap
	 */
	@IsTest
	private static void getFieldMetadataMapReturnsAllFields()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Test.startTest();

		Map<String, UTIL_SObjectDescribe.FieldMetadata> metadataMap = foobarDescribe.getFieldMetadataMap();

		Test.stopTest();

		Assert.isFalse(metadataMap.isEmpty(), MSG_NOT_EMPTY);
		Assert.isTrue(metadataMap.containsKey(SEL_Foobar.FIELD_NAME.toLowerCase()), 'Should contain Name field');

		UTIL_SObjectDescribe.FieldMetadata nameMetadata = metadataMap.get(SEL_Foobar.FIELD_NAME.toLowerCase());
		Assert.areEqual(SEL_Foobar.FIELD_NAME, nameMetadata.name, 'Name should have correct original case');
		Assert.areEqual(SEL_Foobar.FIELD_NAME.toLowerCase(), nameMetadata.nameLowerCase, 'Should have lowercase name');
		Assert.isTrue(nameMetadata.isSelectableInQuery, 'Name should be selectable');
	}

	/**
	 * @description Tests getFieldMetadata returns metadata for specific field
	 *
	 * @see UTIL_SObjectDescribe.getFieldMetadata
	 */
	@IsTest
	private static void getFieldMetadataReturnsSpecificField()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Test.startTest();

		UTIL_SObjectDescribe.FieldMetadata metadata = foobarDescribe.getFieldMetadata(SEL_Foobar.FIELD_NAME);
		UTIL_SObjectDescribe.FieldMetadata metadataLowerCase = foobarDescribe.getFieldMetadata(SEL_Foobar.FIELD_NAME.toLowerCase());
		UTIL_SObjectDescribe.FieldMetadata metadataUpperCase = foobarDescribe.getFieldMetadata(SEL_Foobar.FIELD_NAME.toUpperCase());

		Test.stopTest();

		Assert.isNotNull(metadata, 'Should return metadata for valid field');
		Assert.areEqual(SEL_Foobar.FIELD_NAME, metadata.name, 'Should have correct field name');
		Assert.isTrue(metadata === metadataLowerCase, 'Should be case-insensitive');
		Assert.isTrue(metadataLowerCase === metadataUpperCase, 'Should be case-insensitive');
	}

	/**
	 * @description Tests getFieldMetadata returns null for invalid input
	 *
	 * @see UTIL_SObjectDescribe.getFieldMetadata
	 */
	@IsTest
	private static void getFieldMetadataReturnsNullForInvalid()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Test.startTest();

		UTIL_SObjectDescribe.FieldMetadata nullResult = foobarDescribe.getFieldMetadata(null);
		UTIL_SObjectDescribe.FieldMetadata emptyResult = foobarDescribe.getFieldMetadata(UTIL_String.EMPTY);
		UTIL_SObjectDescribe.FieldMetadata blankResult = foobarDescribe.getFieldMetadata(' ');
		UTIL_SObjectDescribe.FieldMetadata invalidResult = foobarDescribe.getFieldMetadata('NonExistentField__c');

		Test.stopTest();

		Assert.isNull(nullResult, MSG_NULL_RESULT);
		Assert.isNull(emptyResult, MSG_NULL_RESULT);
		Assert.isNull(blankResult, MSG_NULL_RESULT);
		Assert.isNull(invalidResult, MSG_NULL_RESULT);
	}

	/**
	 * @description Tests FieldMetadata correctly identifies lookup field properties
	 *
	 * @see UTIL_SObjectDescribe.FieldMetadata
	 */
	@IsTest
	private static void fieldMetadataIdentifiesLookupFields()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);
		String foobarObjectName = UTIL_SObjectDescribe.getObjectNameFromType(Foobar__c.SObjectType);

		Test.startTest();

		UTIL_SObjectDescribe.FieldMetadata lookupMetadata = foobarDescribe.getFieldMetadata(SEL_Foobar.FIELD_LOOKUP);

		Test.stopTest();

		Assert.isNotNull(lookupMetadata, 'Should return metadata for Lookup__c');
		Assert.areEqual(DisplayType.REFERENCE, lookupMetadata.fieldType, 'Should be REFERENCE type');
		Assert.areEqual(SEL_Foobar.RELATIONSHIP_LOOKUP.toLowerCase(), lookupMetadata.relationshipName, 'Should have relationship name');
		Assert.isFalse(lookupMetadata.referenceToObjectNames.isEmpty(), 'Should have reference targets');
		Assert.areEqual(foobarObjectName, lookupMetadata.referenceToObjectNames[0], 'Should reference Foobar__c');
		Assert.isTrue(lookupMetadata.isTraversableReference, 'Lookup__c should be traversable');
	}

	/**
	 * @description Tests FieldMetadata correctly identifies system audit fields as non-traversable
	 *
	 * @see UTIL_SObjectDescribe.FieldMetadata
	 */
	@IsTest
	private static void fieldMetadataIdentifiesSystemFieldsAsNonTraversable()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Test.startTest();

		UTIL_SObjectDescribe.FieldMetadata createdByMetadata = foobarDescribe.getFieldMetadata(SEL_Foobar.FIELD_CREATED_BY_ID);
		UTIL_SObjectDescribe.FieldMetadata ownerMetadata = foobarDescribe.getFieldMetadata(SEL_Foobar.FIELD_OWNER_ID);

		Test.stopTest();

		Assert.isNotNull(createdByMetadata, 'Should return metadata for CreatedById');
		Assert.isFalse(createdByMetadata.isTraversableReference, 'CreatedById should not be traversable');

		Assert.isNotNull(ownerMetadata, 'Should return metadata for OwnerId');
		Assert.isFalse(ownerMetadata.isTraversableReference, 'OwnerId should not be traversable');
	}

	/**
	 * @description Tests that all derived caches are populated on first access only.
	 * Verifies single iteration by checking that all caches are populated after one access.
	 *
	 * @see UTIL_SObjectDescribe.getQueryableFieldNames
	 * @see UTIL_SObjectDescribe.getCreatableRequiredFields
	 */
	@IsTest
	private static void shouldPopulateAllCachesOnFirstAccessOnly()
	{
		UTIL_SObjectDescribe.flushCache();

		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);

		Set<String> queryableFields = foobarDescribe.getQueryableFieldNames();

		Assert.isFalse(queryableFields.isEmpty(), 'Should have queryable fields after first access');

		Set<String> requiredFields = foobarDescribe.getCreatableRequiredFields();
		Map<String, String> relationshipMap = foobarDescribe.getRelationshipFieldMap();
		Map<String, SObjectField> referenceMap = foobarDescribe.getReferenceFieldMap();
		Set<String> traversableFields = foobarDescribe.getTraversableReferenceFields();

		Assert.isNotNull(requiredFields, 'Required fields should be populated');
		Assert.isNotNull(relationshipMap, 'Relationship map should be populated');
		Assert.isNotNull(referenceMap, 'Reference map should be populated');
		Assert.isNotNull(traversableFields, 'Traversable fields should be populated');
	}

	/**
	 * @description Tests that cache is cleared when flushCache is called
	 *
	 * @see UTIL_SObjectDescribe.flushCache
	 * @see UTIL_SObjectDescribe.getQueryableFieldNames
	 */
	@IsTest
	private static void flushCacheClearsDerivedCaches()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);
		Set<String> firstQueryableFields = foobarDescribe.getQueryableFieldNames();

		UTIL_SObjectDescribe.flushCache();

		UTIL_SObjectDescribe newFoobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);
		Set<String> secondQueryableFields = newFoobarDescribe.getQueryableFieldNames();

		Assert.areNotEqual(foobarDescribe, newFoobarDescribe, MSG_DIFFERENT_INSTANCE);
		Assert.areEqual(firstQueryableFields.size(), secondQueryableFields.size(), MSG_SIZE_EQUALITY);
	}

	/**
	 * @description Tests FieldMetadata correctly identifies polymorphic fields as non-traversable
	 *
	 * @see UTIL_SObjectDescribe.FieldMetadata
	 */
	@IsTest
	private static void fieldMetadataIdentifiesPolymorphicFieldsAsNonTraversable()
	{
		UTIL_SObjectDescribe taskDescribe = UTIL_SObjectDescribe.getDescribe(Task.SObjectType);

		Test.startTest();

		UTIL_SObjectDescribe.FieldMetadata whoIdMetadata = taskDescribe.getFieldMetadata('WhoId');

		Test.stopTest();

		Assert.isNotNull(whoIdMetadata, 'Should return metadata for WhoId');
		Assert.areEqual(DisplayType.REFERENCE, whoIdMetadata.fieldType, 'Should be REFERENCE type');
		Assert.isFalse(whoIdMetadata.isTraversableReference, 'WhoId should not be traversable (polymorphic)');
	}

	/**
	 * @description Tests that suffix constants are accessible and have expected values
	 *
	 * @see UTIL_SObjectDescribe.CUSTOM_FIELD_SUFFIX
	 * @see UTIL_SObjectDescribe.CUSTOM_OBJECT_SHARE_SUFFIX
	 * @see UTIL_SObjectDescribe.RELATIONSHIP_SUFFIX
	 */
	@IsTest
	private static void shouldHaveCorrectSuffixConstants()
	{
		Assert.areEqual('__c', UTIL_SObjectDescribe.CUSTOM_FIELD_SUFFIX, 'Custom field suffix should be __c');
		Assert.areEqual('__Share', UTIL_SObjectDescribe.CUSTOM_OBJECT_SHARE_SUFFIX, 'Custom object share suffix should be __Share');
		Assert.areEqual('__r', UTIL_SObjectDescribe.RELATIONSHIP_SUFFIX, 'Relationship suffix should be __r');
	}

	/**
	 * @description Tests getDefaultPicklistValue returns default value when one exists
	 *
	 * @see UTIL_SObjectDescribe.getDefaultPicklistValue
	 */
	@IsTest
	private static void getDefaultPicklistValueReturnsDefaultValue()
	{
		Test.startTest();

		String defaultValue = UTIL_SObjectDescribe.getDefaultPicklistValue(Foobar__c.Picklist__c);

		Test.stopTest();

		Assert.isNotNull(defaultValue, 'Should return a default picklist value');
	}

	/**
	 * @description Tests getDefaultPicklistValue with returnFirstEntryIfNoDefault flag
	 *
	 * @see UTIL_SObjectDescribe.getDefaultPicklistValue
	 */
	@IsTest
	private static void getDefaultPicklistValueReturnsFirstEntryWhenNoDefault()
	{
		Test.startTest();

		String value = UTIL_SObjectDescribe.getDefaultPicklistValue(Foobar__c.Picklist__c, true);

		Test.stopTest();

		Assert.isNotNull(value, 'Should return a picklist value');
	}

	/**
	 * @description Tests getDefaultPicklistValue with DescribeFieldResult overload
	 *
	 * @see UTIL_SObjectDescribe.getDefaultPicklistValue
	 */
	@IsTest
	private static void getDefaultPicklistValueWithDescribeReturnsValue()
	{
		DescribeFieldResult fieldDescribe = Foobar__c.Picklist__c.getDescribe();

		Test.startTest();

		String value = UTIL_SObjectDescribe.getDefaultPicklistValue(fieldDescribe);

		Test.stopTest();

		Assert.isNotNull(value, 'Should return a picklist value');
	}

	/**
	 * @description Tests getDefaultPicklistValue returns null for non-picklist fields
	 *
	 * @see UTIL_SObjectDescribe.getDefaultPicklistValue
	 */
	@IsTest
	private static void getDefaultPicklistValueReturnsNullForNonPicklist()
	{
		Test.startTest();

		String value = UTIL_SObjectDescribe.getDefaultPicklistValue(Foobar__c.Text__c);

		Test.stopTest();

		Assert.isNull(value, MSG_NULL_RESULT);
	}

	/**
	 * @description Tests getDefaultRecordType returns an Id when record types exist
	 *
	 * @see UTIL_SObjectDescribe.getDefaultRecordType
	 */
	@IsTest
	private static void getDefaultRecordTypeReturnsId()
	{
		Test.startTest();

		Id recordTypeId = UTIL_SObjectDescribe.getDefaultRecordType(Account.SObjectType);

		Test.stopTest();

		Assert.isNotNull(recordTypeId, 'Should return a default record type Id');
	}

	/**
	 * @description Tests getDefaultRecordType returns null for null input
	 *
	 * @see UTIL_SObjectDescribe.getDefaultRecordType
	 */
	@IsTest
	private static void getDefaultRecordTypeReturnsNullForNullInput()
	{
		Test.startTest();

		Id recordTypeId = UTIL_SObjectDescribe.getDefaultRecordType(null);

		Test.stopTest();

		Assert.isNull(recordTypeId, MSG_NULL_RESULT);
	}

	/**
	 * @description Tests getRecordTypeByDeveloperName returns null for invalid name, a null SObject type or a
	 * null name. Also tests the developer name is matched without regard to case: lower case and upper case
	 * names find the same record type as the exact name.
	 *
	 * @see UTIL_SObjectDescribe.getRecordTypeByDeveloperName
	 */
	@IsTest
	private static void getRecordTypeByDeveloperNameIgnoresCaseAndReturnsNullForInvalidInput()
	{
		Id exactCaseId = UTIL_SObjectDescribe.getRecordTypeByDeveloperName(Foobar__c.SObjectType, SEL_Foobar.RT_DEFAULT);

		Test.startTest();

		Id recordTypeId = UTIL_SObjectDescribe.getRecordTypeByDeveloperName(Account.SObjectType, 'NonExistentRecordType');
		Id nullTypeId = UTIL_SObjectDescribe.getRecordTypeByDeveloperName(null, RT_MASTER);
		Id nullNameId = UTIL_SObjectDescribe.getRecordTypeByDeveloperName(Foobar__c.SObjectType, null);
		Id lowerCaseId = UTIL_SObjectDescribe.getRecordTypeByDeveloperName(Foobar__c.SObjectType, SEL_Foobar.RT_DEFAULT.toLowerCase());
		Id upperCaseId = UTIL_SObjectDescribe.getRecordTypeByDeveloperName(Foobar__c.SObjectType, SEL_Foobar.RT_DEFAULT.toUpperCase());

		Test.stopTest();

		Assert.isNull(recordTypeId, 'Expected no record type for an unknown developer name');
		Assert.isNull(nullTypeId, 'Expected no record type for a null SObject type');
		Assert.isNull(nullNameId, 'Expected no record type for a null developer name');
		Assert.isNotNull(exactCaseId, 'Expected the exact developer name to find the record type');
		Assert.areEqual(exactCaseId, lowerCaseId, 'Expected a lower case developer name to find the same record type');
		Assert.areEqual(exactCaseId, upperCaseId, 'Expected an upper case developer name to find the same record type');
	}

	/**
	 * @description Tests isRecordTypeAvailable returns true when the named record type exists and is
	 * available to the running user. Asserts against the master record type, which is available to every
	 * user in any org, so the test holds in both the unmanaged dev org and a managed subscriber install —
	 * a packaged custom record type's visibility does not propagate to subscriber profiles/permission
	 * sets, so its availability to the test-running user cannot be assumed. Also tests the developer name is
	 * matched without regard to case, that many repeated lookups with mixed case all find it, and that a
	 * blank name is not available.
	 *
	 * @see UTIL_SObjectDescribe.isRecordTypeAvailable
	 */
	@IsTest
	private static void isRecordTypeAvailableReturnsTrueForAvailableRecordType()
	{
		Integer lookupCount = 50;

		Test.startTest();

		Boolean available = UTIL_SObjectDescribe.isRecordTypeAvailable(Foobar__c.SObjectType, RT_MASTER);
		Boolean lowerCaseAvailable = UTIL_SObjectDescribe.isRecordTypeAvailable(Foobar__c.SObjectType, RT_MASTER.toLowerCase());
		Boolean upperCaseAvailable = UTIL_SObjectDescribe.isRecordTypeAvailable(Foobar__c.SObjectType, RT_MASTER.toUpperCase());
		Boolean blankNameAvailable = UTIL_SObjectDescribe.isRecordTypeAvailable(Foobar__c.SObjectType, ' ');

		Integer availableCount = 0;
		for(Integer index = 0; index < lookupCount; index++)
		{
			String developerName = Math.mod(index, 2) == 0 ? RT_MASTER.toLowerCase() : RT_MASTER.toUpperCase();
			availableCount += UTIL_SObjectDescribe.isRecordTypeAvailable(Foobar__c.SObjectType, developerName) ? 1 : 0;
		}

		Test.stopTest();

		Assert.isTrue(available, 'Expected the master record type to be available to every user');
		Assert.isTrue(lowerCaseAvailable, 'Expected a lower case developer name to find the record type and report it available');
		Assert.isTrue(upperCaseAvailable, 'Expected an upper case developer name to find the record type and report it available');
		Assert.isFalse(blankNameAvailable, 'Expected a blank developer name to find no record type, so it is not available');
		Assert.areEqual(lookupCount, availableCount, 'Expected every repeated lookup to find the record type and report it available');
	}

	/**
	 * @description Tests isRecordTypeAvailable returns false when no record type matches the developer
	 * name — the resolver finds no RecordTypeInfo, so the type cannot be available to anyone.
	 *
	 * @see UTIL_SObjectDescribe.isRecordTypeAvailable
	 */
	@IsTest
	private static void isRecordTypeAvailableReturnsFalseForUnknownRecordType()
	{
		Test.startTest();

		Boolean available = UTIL_SObjectDescribe.isRecordTypeAvailable(Foobar__c.SObjectType, 'NonExistentRecordType');

		Test.stopTest();

		Assert.isFalse(available, 'An unknown developer name resolves to no record type, so it is not available');
	}

	/**
	 * @description Tests FieldsMap.keySet() override returns keys
	 *
	 * @see UTIL_SObjectDescribe.FieldsMap.keySet
	 */
	@IsTest
	private static void fieldsMapKeySetReturnsKeys()
	{
		UTIL_SObjectDescribe foobarDescribe = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType);
		UTIL_SObjectDescribe.FieldsMap fields = foobarDescribe.getFields();

		Test.startTest();

		Set<String> keys = fields.keySet();
		Set<String> keysWithNamespace = fields.keySet(true);

		Test.stopTest();

		Assert.isFalse(keys.isEmpty(), MSG_NOT_EMPTY);
		Assert.isFalse(keysWithNamespace.isEmpty(), MSG_NOT_EMPTY);
	}

	/**
	 * @description Tests GlobalDescribeMap.keySet() and keySet(true) overrides return keys
	 *
	 * @see UTIL_SObjectDescribe.GlobalDescribeMap.keySet
	 */
	@IsTest
	private static void globalDescribeMapKeySetReturnsKeys()
	{
		UTIL_SObjectDescribe.GlobalDescribeMap globalDescribe = UTIL_SObjectDescribe.getGlobalDescribe();

		Test.startTest();

		Set<String> keys = globalDescribe.keySet();
		Set<String> keysWithNamespace = globalDescribe.keySet(true);

		Test.stopTest();

		Assert.isFalse(keys.isEmpty(), MSG_NOT_EMPTY);
		Assert.isFalse(keysWithNamespace.isEmpty(), MSG_NOT_EMPTY);
	}

	/**
	 * @description Tests getPicklistEntriesMap with SObjectField returns map keyed by label
	 *
	 * @see UTIL_SObjectDescribe.getPicklistEntriesMap
	 */
	@IsTest
	private static void getPicklistEntriesMapBySObjectFieldReturnsMap()
	{
		Test.startTest();

		Map<String, String> entriesMap = UTIL_SObjectDescribe.getPicklistEntriesMap(Foobar__c.Picklist__c);

		Test.stopTest();

		Assert.isFalse(entriesMap.isEmpty(), MSG_NOT_EMPTY);
	}

	/**
	 * @description Tests getPicklistEntriesMap with SObjectField and useLabelAsKey flag
	 *
	 * @see UTIL_SObjectDescribe.getPicklistEntriesMap
	 */
	@IsTest
	private static void getPicklistEntriesMapBySObjectFieldWithKeyFlag()
	{
		Test.startTest();

		Map<String, String> labelKeyedMap = UTIL_SObjectDescribe.getPicklistEntriesMap(Foobar__c.Picklist__c, true);
		Map<String, String> valueKeyedMap = UTIL_SObjectDescribe.getPicklistEntriesMap(Foobar__c.Picklist__c, false);

		Test.stopTest();

		Assert.isFalse(labelKeyedMap.isEmpty(), 'Label-keyed map should not be empty');
		Assert.isFalse(valueKeyedMap.isEmpty(), 'Value-keyed map should not be empty');
	}

	/**
	 * @description Tests getObjectFieldReferenceMap returns reference fields keyed by relationship name
	 *
	 * @see UTIL_SObjectDescribe.getObjectFieldReferenceMap
	 */
	@IsTest
	private static void getObjectFieldReferenceMapReturnsReferenceFields()
	{
		Test.startTest();

		Map<String, SObjectField> referenceMap = UTIL_SObjectDescribe.getObjectFieldReferenceMap(SEL_Foobar.OBJECT_NAME);

		Test.stopTest();

		Assert.isFalse(referenceMap.isEmpty(), MSG_NOT_EMPTY);
	}

	/**
	 * @description Tests getNestableFieldNames with one argument returns nested field names
	 *
	 * @see UTIL_SObjectDescribe.getNestableFieldNames
	 */
	@IsTest
	private static void getNestableFieldNamesReturnsNestedFields()
	{
		Test.startTest();

		Set<String> fieldNames = UTIL_SObjectDescribe.getNestableFieldNames(SEL_Foobar.OBJECT_NAME);

		Test.stopTest();

		Assert.isFalse(fieldNames.isEmpty(), 'Should return nestable field names');
	}

	/**
	 * @description Tests getAllFieldNames with SObjectType returns queryable field names
	 *
	 * @see UTIL_SObjectDescribe.getAllFieldNames
	 */
	@IsTest
	private static void getAllFieldNamesBySObjectTypeReturnsFields()
	{
		Test.startTest();

		Set<String> fieldNames = UTIL_SObjectDescribe.getAllFieldNames(Foobar__c.SObjectType);

		Test.stopTest();

		Assert.isFalse(fieldNames.isEmpty(), 'Should return field names');
		Assert.isTrue(fieldNames.contains('Name'), 'Should contain Name field');
	}

	/**
	 * @description Tests that invalid field names are filtered out and valid ones retained.
	 *
	 * @see UTIL_SObjectDescribe.extractValidObjectFieldNames
	 */
	@IsTest
	private static void extractValidFieldNames()
	{
		Set<String> inputFields = UTIL_SObjectDescribe.getSObjectFieldNames(new Set<SObjectField>(new SEL_Foobar().fields));
		final String invalidFieldName = 'Invalid';
		inputFields.add(invalidFieldName);

		Test.startTest();

		Set<String> outputFields = UTIL_SObjectDescribe.extractValidObjectFieldNames(SEL_Foobar.OBJECT_NAME, inputFields);

		Test.stopTest();

		Assert.isFalse(outputFields.isEmpty(), MSG_NO_FIELDS_RETURNED);
		Assert.areNotEqual(inputFields, outputFields, 'Sets should not be equal');
		Assert.isFalse(outputFields.contains(invalidFieldName), 'Field was not removed');

		inputFields.remove(invalidFieldName);
		Assert.isTrue(inputFields.removeAll(outputFields), 'Expected fields to be removed');
		Assert.isTrue(
				inputFields.isEmpty(),
				String.format(
						'The expected fields were not retrieved: Input Fields: "{0}", Output Fields "{1}',
						new List<Object> {inputFields, outputFields}
				)
		);
	}

	/**
	 * @description Tests that a custom relationship traversal is validated correctly.
	 *
	 * @see UTIL_SObjectDescribe.extractValidObjectFieldNames
	 */
	@IsTest
	private static void extractValidFieldNamesWithCustomRelationship()
	{
		Set<String> inputFields = new Set<String> {SEL_Foobar.RELATIONSHIP_LOOKUP + '.Name'};

		Test.startTest();

		Set<String> outputFields = UTIL_SObjectDescribe.extractValidObjectFieldNames(SEL_Foobar.OBJECT_NAME, inputFields);

		Test.stopTest();

		Assert.isTrue(outputFields.contains(SEL_Foobar.RELATIONSHIP_LOOKUP + '.Name'), 'Custom relationship traversal should be valid');
	}

	/**
	 * @description Tests that a standard relationship traversal is validated correctly.
	 *
	 * @see UTIL_SObjectDescribe.extractValidObjectFieldNames
	 */
	@IsTest
	private static void extractValidFieldNamesWithStandardRelationship()
	{
		Set<String> inputFields = new Set<String> {'CreatedBy.Name'};

		Test.startTest();

		Set<String> outputFields = UTIL_SObjectDescribe.extractValidObjectFieldNames(SEL_Foobar.OBJECT_NAME, inputFields);

		Test.stopTest();

		Assert.isTrue(outputFields.contains('CreatedBy.Name'), 'Standard relationship traversal should be valid');
	}

	/**
	 * @description Tests that a Foobar__c Id resolves to the correct object name.
	 *
	 * @see UTIL_SObjectDescribe.getObjectNameFromId
	 */
	@IsTest
	private static void resolveObjectNameFromId()
	{
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion(true).build();

		Test.startTest();

		String objectName = UTIL_SObjectDescribe.getObjectNameFromId(record.Id);

		Test.stopTest();

		Assert.areEqual(SEL_Foobar.OBJECT_NAME, objectName, MSG_INCORRECT_OBJECT_NAME);
	}

	/**
	 * @description Tests that a Foobar__c Id resolves to Foobar__c.SObjectType.
	 *
	 * @see UTIL_SObjectDescribe.getSObjectTypeById
	 */
	@IsTest
	private static void resolveSObjectTypeById()
	{
		Foobar__c record = (Foobar__c)TST_Builder.of(Foobar__c.SObjectType).withoutInsertion(true).build();

		Test.startTest();

		SObjectType objectType = UTIL_SObjectDescribe.getSObjectTypeById(record.Id);

		Test.stopTest();

		Assert.areEqual(Foobar__c.SObjectType, objectType, MSG_INCORRECT_OBJECT_TYPE);
	}

	/**
	 * @description Tests that a valid name returns SObjectType and an invalid name returns null.
	 *
	 * @see UTIL_SObjectDescribe.getSObjectTypeByName
	 */
	@IsTest
	private static void resolveSObjectTypeByName()
	{
		Test.startTest();

		SObjectType validObjectType = UTIL_SObjectDescribe.getSObjectTypeByName(SEL_Foobar.OBJECT_NAME);
		SObjectType invalidObjectType = UTIL_SObjectDescribe.getSObjectTypeByName(SEL_Foobar.FIELD_DECIMAL);

		Test.stopTest();

		Assert.areEqual(Foobar__c.SObjectType, validObjectType, MSG_INCORRECT_OBJECT_TYPE);
		Assert.isNull(invalidObjectType, MSG_NULL_RESULT);
	}

	/**
	 * @description Tests that FieldListBuilder single-arg constructor builds a comma-delimited field list.
	 *
	 * @see UTIL_SObjectDescribe.FieldListBuilder
	 */
	@IsTest
	private static void fieldListBuilderShouldBuildFromFieldTokens()
	{
		Test.startTest();

		UTIL_SObjectDescribe.FieldListBuilder builder = new UTIL_SObjectDescribe.FieldListBuilder
				(
						new List<SObjectField> {Account.Name, Account.Industry}
				);

		Test.stopTest();

		String result = builder.toString();
		Assert.isTrue(result.contains(Account.Name.getDescribe().getName()), 'Should contain Name field');
		Assert.isTrue(result.contains(Account.Industry.getDescribe().getName()), 'Should contain Industry field');
	}

	/**
	 * @description Tests that getAllFieldInformation returns display metadata for every field on the object.
	 *
	 * @see UTIL_SObjectDescribe.getAllFieldInformation
	 */
	@IsTest
	private static void getAllFieldInformationReturnsEveryField()
	{
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> fields = UTIL_SObjectDescribe.getAllFieldInformation(SEL_Foobar.OBJECT_NAME);

		Assert.isFalse(fields.isEmpty(), 'Every field on the object should be returned');
		Assert.isNotNull(fields.get('Name'), 'The Name field should be present');
	}

	/**
	 * @description Tests that getFieldInformation returns the label and DisplayType name for a requested field.
	 *
	 * @see UTIL_SObjectDescribe.getFieldInformation
	 */
	@IsTest
	private static void getFieldInformationReturnsRequestedFieldMetadata()
	{
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> fields = UTIL_SObjectDescribe.getFieldInformation(SEL_Foobar.OBJECT_NAME, new List<String> {'Name'});

		UTIL_SObjectDescribe.DTO_FieldInformation nameField = fields.get('Name');
		Assert.isNotNull(nameField, 'The requested field should be returned');
		Assert.isTrue(String.isNotBlank(nameField.fieldLabel), 'The field label should be populated');
		Assert.isTrue(String.isNotBlank(nameField.fieldType), 'The field type should be populated');
		Assert.isNull(nameField.lookupObjectApiName, 'A non-lookup field carries no related object');
	}

	/**
	 * @description Tests that getFieldInformation returns null when the object name is blank.
	 *
	 * @see UTIL_SObjectDescribe.getFieldInformation
	 */
	@IsTest
	private static void getFieldInformationReturnsNullForBlankObjectName()
	{
		Assert.isNull(UTIL_SObjectDescribe.getFieldInformation(UTIL_String.EMPTY, new List<String> {'Name'}), 'A blank object name should yield null');
	}

	/**
	 * @description Tests that getFieldInformation populates the related object API name for a lookup field and
	 * silently skips a field that does not exist on the object.
	 *
	 * @see UTIL_SObjectDescribe.getFieldInformation
	 */
	@IsTest
	private static void getFieldInformationPopulatesLookupAndSkipsUnknownField()
	{
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> fields =
				UTIL_SObjectDescribe.getFieldInformation(SEL_Foobar.OBJECT_NAME, new List<String> {SEL_Foobar.FIELD_LOOKUP, 'NonExistentField__x'});

		Assert.areEqual(1, fields.size(), 'The non-existent field should be skipped');
		UTIL_SObjectDescribe.DTO_FieldInformation lookupField = fields.get(SEL_Foobar.FIELD_LOOKUP);
		Assert.isNotNull(lookupField, 'The lookup field should be returned');
		Assert.areEqual(DisplayType.REFERENCE.name(), lookupField.fieldType, 'A lookup field is typed REFERENCE');
		Assert.isTrue(String.isNotBlank(lookupField.lookupObjectApiName), 'The related object API name should be populated');
	}

	/**
	 * @description Tests that isLookupField is true for a lookup field and false for a text field and for a null
	 * describe result.
	 *
	 * @see UTIL_SObjectDescribe.isLookupField
	 */
	@IsTest
	private static void isLookupFieldAnswersTrueOnlyForALookupField()
	{
		Assert.isTrue(UTIL_SObjectDescribe.isLookupField(UTIL_SObjectDescribe.getCachedFieldDescribe(Foobar__c.Lookup__c)), 'A lookup field is a lookup field');
		Assert.isFalse(UTIL_SObjectDescribe.isLookupField(UTIL_SObjectDescribe.getCachedFieldDescribe(Foobar__c.Email__c)), 'A text field is not a lookup field');
		Assert.isFalse(UTIL_SObjectDescribe.isLookupField(null), 'A null describe result is not a lookup field');
	}

	/**
	 * @description Tests that isLookupFieldType is true for the lookup field type only, and false for a text type and
	 * for a null type.
	 *
	 * @see UTIL_SObjectDescribe.isLookupFieldType
	 */
	@IsTest
	private static void isLookupFieldTypeAnswersTrueOnlyForTheLookupType()
	{
		Assert.isTrue(UTIL_SObjectDescribe.isLookupFieldType(DisplayType.REFERENCE), 'The lookup type is the lookup type');
		Assert.isFalse(UTIL_SObjectDescribe.isLookupFieldType(DisplayType.STRING), 'A text type is not the lookup type');
		Assert.isFalse(UTIL_SObjectDescribe.isLookupFieldType(null), 'A null type is not the lookup type');
	}

	/**
	 * @description Tests that the type-filtered getFieldInformation overload builds metadata only for
	 * fields whose DisplayType is in the allowed set, skipping the rest before any DTO is constructed.
	 *
	 * @see UTIL_SObjectDescribe.getFieldInformation
	 */
	@IsTest
	private static void getFieldInformationFiltersToAllowedTypes()
	{
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> fields = UTIL_SObjectDescribe.getFieldInformation
				(
						SEL_Foobar.OBJECT_NAME,
						new List<String> {SEL_Foobar.FIELD_LOOKUP, 'Name'},
						new Set<DisplayType> {DisplayType.REFERENCE}
				);

		Assert.areEqual(1, fields.size(), 'Only the REFERENCE-typed field is kept; the non-matching field is skipped');
		Assert.isNotNull(fields.get(SEL_Foobar.FIELD_LOOKUP), 'The REFERENCE lookup field is included');
		Assert.isNull(fields.get('Name'), 'A non-REFERENCE field is excluded by the allowed-types filter');
	}

	/**
	 * @description Tests that the type-filtered getAllFieldInformation overload returns only fields whose
	 * DisplayType is in the allowed set across the whole object.
	 *
	 * @see UTIL_SObjectDescribe.getAllFieldInformation
	 */
	@IsTest
	private static void getAllFieldInformationWithAllowedTypesExcludesOtherTypes()
	{
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> fields =
				UTIL_SObjectDescribe.getAllFieldInformation(SEL_Foobar.OBJECT_NAME, new Set<DisplayType> {DisplayType.REFERENCE});

		Assert.isFalse(fields.isEmpty(), 'The object exposes at least one REFERENCE field');
		Assert.isNotNull(fields.get(SEL_Foobar.FIELD_LOOKUP), 'The REFERENCE lookup field is included');
		Assert.isNull(fields.get('Name'), 'A non-REFERENCE field is excluded from the all-fields filtered result');
		for(UTIL_SObjectDescribe.DTO_FieldInformation field : fields.values())
		{
			Assert.areEqual(DisplayType.REFERENCE.name(), field.fieldType, 'Every returned field is the allowed REFERENCE type');
		}
	}

	/**
	 * @description Tests that the system-managed exclusion skips read-only fields Salesforce controls
	 * under the hood — here the standard `Case.CaseNumber` auto-number (a text-typed field that is not
	 * writable) is dropped while the writable `Case.Subject` text field is kept. Field-level security is
	 * not consulted; the exclusion is purely intrinsic (formula / roll-up / auto-number).
	 *
	 * @see UTIL_SObjectDescribe.getAllFieldInformation
	 */
	@IsTest
	private static void getAllFieldInformationExcludesSystemManagedReadOnlyFields()
	{
		Set<DisplayType> textTypes = new Set<DisplayType> {DisplayType.STRING, DisplayType.TEXTAREA, DisplayType.EMAIL, DisplayType.PHONE, DisplayType.URL};

		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> withoutExclusion = UTIL_SObjectDescribe.getAllFieldInformation('Case', textTypes, false);
		Assert.isNotNull(withoutExclusion.get('CaseNumber'), 'the auto-number field is text-shaped, so the type gate alone still includes it');

		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> withExclusion = UTIL_SObjectDescribe.getAllFieldInformation('Case', textTypes, true);
		Assert.isNull(withExclusion.get('CaseNumber'), 'the auto-number field Salesforce assigns is excluded as system-managed');
		Assert.isNotNull(withExclusion.get('Subject'), 'a writable text field is still included');
	}

	/**
	 * @description Tests that isObjectAccessible answers object-level read access for the current
	 * context and resolves a null type to false instead of throwing. The live-versus-cached
	 * discrimination — a request-cached describe handle answers for whichever context first
	 * described the type, the wrong answer under System.runAs — is witnessed end to end by the
	 * Chain Monitor's stream-seed gate test, which runs a permission-less user against a primed
	 * transaction.
	 *
	 * @see UTIL_SObjectDescribe.isObjectAccessible
	 */
	@IsTest
	private static void shouldAnswerObjectAccessibilityForCurrentContext()
	{
		Assert.isTrue(UTIL_SObjectDescribe.isObjectAccessible(Account.SObjectType), 'The running test context can read a standard object');
		Assert.isFalse(UTIL_SObjectDescribe.isObjectAccessible(null), 'A null type resolves false instead of throwing');
	}

	/**
	 * @description Tests that isObjectCreateable answers for the user the code runs as. A user who may only read
	 * Foobar__c gets false. A user who may also create it gets true in the same test, so the answer is not kept from
	 * one user to the next. A null type gives false instead of an error.
	 *
	 * @see UTIL_SObjectDescribe.isObjectCreateable
	 */
	@IsTest
	private static void shouldAnswerObjectCreateAccessForTheRunningUser()
	{
		User readOnlyUser = insertFoobarUser(READ_ONLY_PERMISSIONS);
		User fullAccessUser = insertFoobarUser(FULL_PERMISSIONS);

		System.runAs(readOnlyUser)
		{
			Assert.isFalse(UTIL_SObjectDescribe.isObjectCreateable(Foobar__c.SObjectType), 'Expected false for a user who may only read the object');
		}
		System.runAs(fullAccessUser)
		{
			Assert.isTrue(UTIL_SObjectDescribe.isObjectCreateable(Foobar__c.SObjectType), 'Expected true for a user who may create the object');
		}
		Assert.isFalse(UTIL_SObjectDescribe.isObjectCreateable(null), 'Expected false for a null type');
	}

	/**
	 * @description Tests that isObjectUpdateable answers for the user the code runs as. A user who may only read
	 * Foobar__c gets false. A user who may also edit it gets true in the same test, so the answer is not kept from
	 * one user to the next. A null type gives false instead of an error.
	 *
	 * @see UTIL_SObjectDescribe.isObjectUpdateable
	 */
	@IsTest
	private static void shouldAnswerObjectEditAccessForTheRunningUser()
	{
		User readOnlyUser = insertFoobarUser(READ_ONLY_PERMISSIONS);
		User fullAccessUser = insertFoobarUser(FULL_PERMISSIONS);

		System.runAs(readOnlyUser)
		{
			Assert.isFalse(UTIL_SObjectDescribe.isObjectUpdateable(Foobar__c.SObjectType), 'Expected false for a user who may only read the object');
		}
		System.runAs(fullAccessUser)
		{
			Assert.isTrue(UTIL_SObjectDescribe.isObjectUpdateable(Foobar__c.SObjectType), 'Expected true for a user who may edit the object');
		}
		Assert.isFalse(UTIL_SObjectDescribe.isObjectUpdateable(null), 'Expected false for a null type');
	}

	/**
	 * @description Tests that isObjectDeletable answers for the user the code runs as. A user who may only read
	 * Foobar__c gets false. A user who may also delete it gets true in the same test, so the answer is not kept from
	 * one user to the next. A null type gives false instead of an error.
	 *
	 * @see UTIL_SObjectDescribe.isObjectDeletable
	 */
	@IsTest
	private static void shouldAnswerObjectDeleteAccessForTheRunningUser()
	{
		User readOnlyUser = insertFoobarUser(READ_ONLY_PERMISSIONS);
		User fullAccessUser = insertFoobarUser(FULL_PERMISSIONS);

		System.runAs(readOnlyUser)
		{
			Assert.isFalse(UTIL_SObjectDescribe.isObjectDeletable(Foobar__c.SObjectType), 'Expected false for a user who may only read the object');
		}
		System.runAs(fullAccessUser)
		{
			Assert.isTrue(UTIL_SObjectDescribe.isObjectDeletable(Foobar__c.SObjectType), 'Expected true for a user who may delete the object');
		}
		Assert.isFalse(UTIL_SObjectDescribe.isObjectDeletable(null), 'Expected false for a null type');
	}

	/**
	 * @description Tests that isObjectUndeletable answers for the user the code runs as. Undelete means bringing a
	 * deleted record back from the recycle bin, and needs the delete permission. A user who may only read Foobar__c
	 * gets false. A user who may also delete it gets true in the same test, so the answer is not kept from one user to
	 * the next. A null type gives false instead of an error.
	 *
	 * @see UTIL_SObjectDescribe.isObjectUndeletable
	 */
	@IsTest
	private static void shouldAnswerObjectUndeleteAccessForTheRunningUser()
	{
		User readOnlyUser = insertFoobarUser(READ_ONLY_PERMISSIONS);
		User fullAccessUser = insertFoobarUser(FULL_PERMISSIONS);

		System.runAs(readOnlyUser)
		{
			Assert.isFalse(UTIL_SObjectDescribe.isObjectUndeletable(Foobar__c.SObjectType), 'Expected false for a user who may only read the object');
		}
		System.runAs(fullAccessUser)
		{
			Assert.isTrue(UTIL_SObjectDescribe.isObjectUndeletable(Foobar__c.SObjectType), 'Expected true for a user who may delete the object');
		}
		Assert.isFalse(UTIL_SObjectDescribe.isObjectUndeletable(null), 'Expected false for a null type');
	}

	/**
	 * @description Tests that isFieldAccessible answers for the user the code runs as. An administrator can read
	 * Foobar__c.Email__c. A user whose permission set leaves that one field out cannot, but can still read the Name
	 * field and Text__c, a field the permission set grants. The administrator is asked before and after that user,
	 * so the test shows the answer is not kept from one user to the next. A null field gives false instead of an
	 * error.
	 *
	 * @see UTIL_SObjectDescribe.isFieldAccessible
	 */
	@IsTest
	private static void shouldAnswerFieldReadAccessForTheRunningUser()
	{
		User administrator = TST_Factory.newUserWithPermissionSet
				(
						SEL_Profile.PROFILE_SYSTEM_ADMIN,
						UTIL_Random.randomName(),
						SEL_PermissionSet.ADMIN_PERMISSION_SET_API_NAME
				);
		User hiddenFieldUser = insertFoobarUser(READ_ONLY_PERMISSIONS);

		System.runAs(administrator)
		{
			Assert.isTrue(UTIL_SObjectDescribe.isFieldAccessible(Foobar__c.Email__c), 'Expected an administrator to read the field');
		}
		System.runAs(hiddenFieldUser)
		{
			Assert.isFalse(UTIL_SObjectDescribe.isFieldAccessible(Foobar__c.Email__c), 'Expected false for the field the permission set leaves out');
			Assert.isTrue(UTIL_SObjectDescribe.isFieldAccessible(Foobar__c.Name), 'Expected true for the Name field of an object the user can read');
			Assert.isTrue(UTIL_SObjectDescribe.isFieldAccessible(Foobar__c.Text__c), 'Expected true for a field the permission set grants');
		}
		System.runAs(administrator)
		{
			Assert.isTrue(UTIL_SObjectDescribe.isFieldAccessible(Foobar__c.Email__c), 'Expected the administrator to still read the field after the other user');
		}
		Assert.isFalse(UTIL_SObjectDescribe.isFieldAccessible(null), 'Expected false for a null field');
	}

	/**
	 * @description Tests that isFieldUpdateable answers for the user the code runs as. An administrator can change
	 * Foobar__c.Email__c. A user who may edit Foobar__c records, but whose permission set leaves that one field out,
	 * cannot change it, but can still change Text__c, a field the permission set grants. No user can change a formula
	 * field.
	 *
	 * The administrator is asked before and after that user, so the test shows the answer is not kept from one user to
	 * the next. A null field gives false instead of an error.
	 *
	 * @see UTIL_SObjectDescribe.isFieldUpdateable
	 */
	@IsTest
	private static void shouldAnswerFieldEditAccessForTheRunningUser()
	{
		User administrator = TST_Factory.newUserWithPermissionSet
				(
						SEL_Profile.PROFILE_SYSTEM_ADMIN,
						UTIL_Random.randomName(),
						SEL_PermissionSet.ADMIN_PERMISSION_SET_API_NAME
				);
		User hiddenFieldUser = insertFoobarUser(FULL_PERMISSIONS);

		System.runAs(administrator)
		{
			Assert.isTrue(UTIL_SObjectDescribe.isFieldUpdateable(Foobar__c.Email__c), 'Expected an administrator to change the field');
		}
		System.runAs(hiddenFieldUser)
		{
			Assert.isFalse(UTIL_SObjectDescribe.isFieldUpdateable(Foobar__c.Email__c), 'Expected false for the field the permission set leaves out');
			Assert.isTrue(UTIL_SObjectDescribe.isFieldUpdateable(Foobar__c.Text__c), 'Expected true for a field the permission set grants');
			Assert.isFalse(UTIL_SObjectDescribe.isFieldUpdateable(Foobar__c.Formula__c), 'Expected false for a formula field');
		}
		System.runAs(administrator)
		{
			Assert.isTrue(UTIL_SObjectDescribe.isFieldUpdateable(Foobar__c.Email__c), 'Expected the administrator to still change the field after the other user');
		}
		Assert.isFalse(UTIL_SObjectDescribe.isFieldUpdateable(null), 'Expected false for a null field');
	}

	/**
	 * @description Tests that a field the running user cannot read is not marked as safe to put in a query. The user's
	 * permission set leaves Foobar__c.Email__c out but grants Text__c, so Email__c is not selectable and Text__c is.
	 * Both answers are checked together in one assertion.
	 *
	 * @see UTIL_SObjectDescribe.getFieldMetadata
	 */
	@IsTest
	private static void shouldNotBeSelectableWhenTheUserCannotReadTheField()
	{
		System.runAs(insertFoobarUser(READ_ONLY_PERMISSIONS))
		{
			Assert.areEqual
					(
							new List<Boolean> {false, true},
							new List<Boolean>
							{
									UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType)
											.getFieldMetadata(UTIL_SObjectDescribe.getCachedFieldName(Foobar__c.Email__c)).isSelectableInQuery,
									UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType)
											.getFieldMetadata(UTIL_SObjectDescribe.getCachedFieldName(Foobar__c.Text__c)).isSelectableInQuery
							},
							'Expected Email__c, which the user cannot read, not to be selectable, and Text__c, which the user can read, to be selectable'
					);
		}
	}

	/**
	 * @description A text field can be copied into another text field, such as an email field.
	 *
	 * @see UTIL_SObjectDescribe.canCopyValue
	 */
	@IsTest
	private static void shouldAllowTextIntoText()
	{
		Assert.isTrue(UTIL_SObjectDescribe.canCopyValue(Foobar__c.Text__c, Foobar__c.Email__c), 'Expected text to be copied into an email field');
	}

	/**
	 * @description A record Id can be copied into a text field.
	 *
	 * @see UTIL_SObjectDescribe.canCopyValue
	 */
	@IsTest
	private static void shouldAllowAnIdIntoText()
	{
		Assert.isTrue(UTIL_SObjectDescribe.canCopyValue(Foobar__c.Id, Foobar__c.Text__c), 'Expected a record Id to be copied into a text field');
	}

	/**
	 * @description A whole number can be copied into a field that takes decimal numbers, such as a currency field.
	 *
	 * @see UTIL_SObjectDescribe.canCopyValue
	 */
	@IsTest
	private static void shouldAllowAWholeNumberIntoADecimalNumber()
	{
		Assert.isTrue(UTIL_SObjectDescribe.canCopyValue(Account.NumberOfEmployees, Account.AnnualRevenue), 'Expected a whole number to be copied into a currency field');
	}

	/**
	 * @description A decimal number cannot be copied into a whole number field, because Salesforce will not put it there.
	 * Custom number fields are described as decimal numbers, so the whole number field here is a standard one.
	 *
	 * @see UTIL_SObjectDescribe.canCopyValue
	 */
	@IsTest
	private static void shouldRefuseADecimalNumberIntoAWholeNumber()
	{
		Assert.areEqual(DisplayType.INTEGER, UTIL_SObjectDescribe.getCachedFieldDescribe(Account.NumberOfEmployees).getType(), 'Expected a whole number field');
		Assert.isFalse(UTIL_SObjectDescribe.canCopyValue(Account.AnnualRevenue, Account.NumberOfEmployees), 'Expected a currency field not to be copied into a whole number');
	}

	/**
	 * @description A text field can be copied into a lookup field. A text value that is not a valid record Id fails
	 * only its own row when the row is saved.
	 *
	 * @see UTIL_SObjectDescribe.canCopyValue
	 */
	@IsTest
	private static void shouldAllowTextIntoALookup()
	{
		Assert.isTrue(UTIL_SObjectDescribe.canCopyValue(Foobar__c.Text__c, Foobar__c.Lookup__c), 'Expected text to be copied into a lookup field');
	}

	/**
	 * @description A lookup field can be copied into another lookup field.
	 *
	 * @see UTIL_SObjectDescribe.canCopyValue
	 */
	@IsTest
	private static void shouldAllowALookupIntoALookup()
	{
		Assert.isTrue(UTIL_SObjectDescribe.canCopyValue(Foobar__c.OwnerId, Foobar__c.Lookup__c), 'Expected a lookup to be copied into a lookup field');
	}

	/**
	 * @description A date cannot be copied into a date and time field: each takes only its own type.
	 *
	 * @see UTIL_SObjectDescribe.canCopyValue
	 */
	@IsTest
	private static void shouldRefuseADateIntoADateAndTime()
	{
		Assert.isFalse(UTIL_SObjectDescribe.canCopyValue(Foobar__c.Date__c, Foobar__c.Datetime__c), 'Expected a date not to be copied into a date and time field');
	}

	/**
	 * @description A field type that the copy rules do not list, such as a multi-select picklist, cannot take a copied
	 * value, even from a field of the same type. A null field gives false instead of an error.
	 *
	 * @see UTIL_SObjectDescribe.canCopyValue
	 */
	@IsTest
	private static void shouldRefuseATypeThatIsNotListed()
	{
		Assert.isFalse
				(
						UTIL_SObjectDescribe.canCopyValue(Foobar__c.PicklistMultiSelect__c, Foobar__c.PicklistMultiSelect__c),
						'Expected a multi-select picklist not to take a copied value'
				);
		Assert.isFalse(UTIL_SObjectDescribe.canCopyValue(null, Foobar__c.Text__c), 'Expected false for a null source field');
	}

	/**
	 * @description A user who can read the Foobar__c phone field asks for the information of the fields they may read
	 * among the named ones. The phone field is kept.
	 *
	 * @see UTIL_SObjectDescribe.getReadableFieldInformation
	 */
	@IsTest
	private static void shouldKeepAFieldTheUserCanRead()
	{
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> fields;

		System.runAs(insertFoobarUserWhoCannotRead(Foobar__c.Email__c))
		{
			Test.startTest();
			fields = UTIL_SObjectDescribe.getReadableFieldInformation(SEL_Foobar.OBJECT_NAME, new List<String> {SEL_Foobar.FIELD_PHONE});
			Test.stopTest();
		}

		Assert.areEqual(new Set<String> {SEL_Foobar.FIELD_PHONE}, fields.keySet(), 'Expected the field the user can read to be kept');
	}

	/**
	 * @description A user who cannot read the Foobar__c email field asks for the information of the fields they may read
	 * among the named ones. The email field is left out.
	 *
	 * @see UTIL_SObjectDescribe.getReadableFieldInformation
	 */
	@IsTest
	private static void shouldLeaveOutAFieldTheUserCannotRead()
	{
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> fields;

		System.runAs(insertFoobarUserWhoCannotRead(Foobar__c.Email__c))
		{
			Test.startTest();
			fields = UTIL_SObjectDescribe.getReadableFieldInformation(SEL_Foobar.OBJECT_NAME, new List<String> {SEL_Foobar.FIELD_EMAIL});
			Test.stopTest();
		}

		Assert.isTrue(fields.isEmpty(), 'Expected the field the user cannot read to be left out, got ' + fields.keySet());
	}

	/**
	 * @description A user asks for the information of the fields they may read among the named ones, and one name is not
	 * a field of Foobar__c. That name is left out, and no error is thrown.
	 *
	 * @see UTIL_SObjectDescribe.getReadableFieldInformation
	 */
	@IsTest
	private static void shouldLeaveOutAFieldNameTheObjectDoesNotHave()
	{
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> fields;

		System.runAs(insertFoobarUserWhoCannotRead(Foobar__c.Email__c))
		{
			Test.startTest();
			fields = UTIL_SObjectDescribe.getReadableFieldInformation(SEL_Foobar.OBJECT_NAME, new List<String> {UNKNOWN_FIELD_NAME});
			Test.stopTest();
		}

		Assert.isTrue(fields.isEmpty(), 'Expected a name the object does not have to be left out, got ' + fields.keySet());
	}

	/**
	 * @description A user asks for the information of the fields they may read on an object name that finds no object.
	 * Both methods that keep only readable fields give an empty map, and no error is thrown. A null list of names gives
	 * an empty map too.
	 *
	 * @see UTIL_SObjectDescribe.getReadableFieldInformation
	 * @see UTIL_SObjectDescribe.getAllReadableFieldInformation
	 */
	@IsTest
	private static void shouldReturnNoFieldInformationForAnUnknownObjectOrANullList()
	{
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> unknownObjectAnswer;
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> unknownObjectAllFieldsAnswer;
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> nullListAnswer;

		System.runAs(insertFoobarUserWhoCannotRead(Foobar__c.Email__c))
		{
			Test.startTest();
			unknownObjectAnswer = UTIL_SObjectDescribe.getReadableFieldInformation(UNKNOWN_OBJECT_NAME, new List<String> {SEL_Foobar.FIELD_NAME});
			unknownObjectAllFieldsAnswer = UTIL_SObjectDescribe.getAllReadableFieldInformation(UNKNOWN_OBJECT_NAME);
			nullListAnswer = UTIL_SObjectDescribe.getReadableFieldInformation(SEL_Foobar.OBJECT_NAME, null);
			Test.stopTest();
		}

		Assert.isTrue(unknownObjectAnswer.isEmpty(), 'Expected no fields for an object name that finds no object, got ' + unknownObjectAnswer.keySet());
		Assert.isTrue
				(
						unknownObjectAllFieldsAnswer.isEmpty(),
						'Expected no fields from the all-fields method for an object name that finds no object, got ' + unknownObjectAllFieldsAnswer.keySet()
				);
		Assert.isTrue(nullListAnswer.isEmpty(), 'Expected no fields for a null list of names, got ' + nullListAnswer.keySet());
	}

	/**
	 * @description A user who cannot read the Foobar__c email field asks for the information of every field they may
	 * read. The email field is left out, and the phone and name fields, which the user may read, are kept.
	 *
	 * @see UTIL_SObjectDescribe.getAllReadableFieldInformation
	 */
	@IsTest
	private static void shouldLeaveOutAFieldTheUserCannotReadFromAllFields()
	{
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> fields;

		System.runAs(insertFoobarUserWhoCannotRead(Foobar__c.Email__c))
		{
			Test.startTest();
			fields = UTIL_SObjectDescribe.getAllReadableFieldInformation(SEL_Foobar.OBJECT_NAME);
			Test.stopTest();
		}

		Assert.isFalse(fields.containsKey(SEL_Foobar.FIELD_EMAIL), 'Expected the email field the user cannot read to be left out');
		Assert.isTrue(fields.containsKey(SEL_Foobar.FIELD_PHONE), 'Expected the phone field the user can read to be kept');
		Assert.isTrue(fields.containsKey(SEL_Foobar.FIELD_NAME), 'Expected the name field the user can read to be kept');
	}

	/**
	 * @description A path of one part is a field of the object itself. A user who can read the Foobar__c phone field,
	 * but not its email field, gets true for the phone field and false for the email field.
	 *
	 * @see UTIL_SObjectDescribe.isFieldPathReadable
	 */
	@IsTest
	private static void shouldCheckAOnePartPathOnTheObjectItself()
	{
		Boolean isPhoneReadable;
		Boolean isEmailReadable;

		System.runAs(insertFoobarUserWhoCannotRead(Foobar__c.Email__c))
		{
			Test.startTest();
			isPhoneReadable = UTIL_SObjectDescribe.isFieldPathReadable(Foobar__c.SObjectType, SEL_Foobar.FIELD_PHONE);
			isEmailReadable = UTIL_SObjectDescribe.isFieldPathReadable(Foobar__c.SObjectType, SEL_Foobar.FIELD_EMAIL);
			Test.stopTest();
		}

		Assert.isTrue(isPhoneReadable, 'Expected true for a field the user can read');
		Assert.isFalse(isEmailReadable, 'Expected false for a field the user cannot read');
	}

	/**
	 * @description A user who cannot read the Foobar__c lookup to another Foobar__c record asks about the phone field
	 * of the related record. The answer is false, because the lookup on the way is not readable. The same user can read
	 * the phone field on the record itself, so it is the lookup that gives false.
	 *
	 * @see UTIL_SObjectDescribe.isFieldPathReadable
	 */
	@IsTest
	private static void shouldRefuseAPathWhoseLookupTheUserCannotRead()
	{
		Boolean isPathReadable;
		Boolean isPhoneReadable;

		System.runAs(insertFoobarUserWhoCannotRead(Foobar__c.Lookup__c))
		{
			Test.startTest();
			isPathReadable = UTIL_SObjectDescribe.isFieldPathReadable(Foobar__c.SObjectType, LOOKUP_RELATIONSHIP_NAME + UTIL_String.DOT + SEL_Foobar.FIELD_PHONE);
			isPhoneReadable = UTIL_SObjectDescribe.isFieldPathReadable(Foobar__c.SObjectType, SEL_Foobar.FIELD_PHONE);
			Test.stopTest();
		}

		Assert.isFalse(isPathReadable, 'Expected false for a path through a lookup the user cannot read');
		Assert.isTrue(isPhoneReadable, 'Expected true for the phone field on the record itself');
	}

	/**
	 * @description A user who can read the Foobar__c lookup, but not the email field, asks about the email field of the
	 * related record. The answer is false, because the last field of the path is not readable.
	 *
	 * @see UTIL_SObjectDescribe.isFieldPathReadable
	 */
	@IsTest
	private static void shouldRefuseAPathWhoseLastFieldTheUserCannotRead()
	{
		Boolean isPathReadable;

		System.runAs(insertFoobarUserWhoCannotRead(Foobar__c.Email__c))
		{
			Test.startTest();
			isPathReadable = UTIL_SObjectDescribe.isFieldPathReadable(Foobar__c.SObjectType, LOOKUP_RELATIONSHIP_NAME + UTIL_String.DOT + SEL_Foobar.FIELD_EMAIL);
			Test.stopTest();
		}

		Assert.isFalse(isPathReadable, 'Expected false for a path whose last field the user cannot read');
	}

	/**
	 * @description A user who can read the Foobar__c lookup, the Foobar__c object and the phone field asks about the
	 * phone field of the related record. The answer is true.
	 *
	 * Letter case does not matter, so the same path written in lower case is readable too. The package namespace does
	 * not matter either, so the same path written without the namespace in front of the relationship name is readable
	 * too.
	 *
	 * @see UTIL_SObjectDescribe.isFieldPathReadable
	 */
	@IsTest
	private static void shouldAllowAPathThroughAReadableLookupToAReadableObject()
	{
		String phonePath = LOOKUP_RELATIONSHIP_NAME + UTIL_String.DOT + SEL_Foobar.FIELD_PHONE;
		String pathWithoutNamespace = LOOKUP_RELATIONSHIP_NAME.removeStart(UTIL_System.getManagedPackageNamespacePrefix()) + UTIL_String.DOT + SEL_Foobar.FIELD_PHONE;
		Boolean isPathReadable;
		Boolean isLowerCasePathReadable;
		Boolean isPathWithoutNamespaceReadable;

		System.runAs(insertFoobarUserWhoCannotRead(Foobar__c.Email__c))
		{
			Test.startTest();
			isPathReadable = UTIL_SObjectDescribe.isFieldPathReadable(Foobar__c.SObjectType, phonePath);
			isLowerCasePathReadable = UTIL_SObjectDescribe.isFieldPathReadable(Foobar__c.SObjectType, phonePath.toLowerCase());
			isPathWithoutNamespaceReadable = UTIL_SObjectDescribe.isFieldPathReadable(Foobar__c.SObjectType, pathWithoutNamespace);
			Test.stopTest();
		}

		Assert.isTrue(isPathReadable, 'Expected true for a path through a readable lookup to a readable object and field');
		Assert.isTrue(isLowerCasePathReadable, 'Expected true for the same path written in lower case');
		Assert.isTrue(isPathWithoutNamespaceReadable, 'Expected true for the same path written without the package namespace');
	}

	/**
	 * @description This is the test of the parent-object check. A user who can read the ApiIssue__c object, but not the
	 * ApiCall__c object, asks about the name of the ApiCall__c record that an ApiIssue__c record points to. The answer
	 * is false, because the object the lookup points to is checked first, and the user cannot read it.
	 *
	 * The platform also reports the lookup from ApiIssue__c to ApiCall__c as not readable when the user cannot read
	 * ApiCall__c, so the lookup check after it would give false as well.
	 *
	 * @see UTIL_SObjectDescribe.isFieldPathReadable
	 */
	@IsTest
	private static void shouldRefuseAPathToAnObjectTheUserCannotRead()
	{
		User userWhoCannotReadCalls = TST_Factory.insertUserWithOneHiddenField
				(
						SEL_Profile.PROFILE_MINIMUM_ACCESS,
						new List<SObjectType> {ApiIssue__c.SObjectType},
						READ_ONLY_PERMISSIONS,
						ApiIssue__c.ErrorMessages__c
				);
		UTIL_SObjectDescribe.flushCache();
		Boolean isLookupReadable;
		Boolean isCallObjectReadable;
		Boolean isPathReadable;

		System.runAs(userWhoCannotReadCalls)
		{
			Test.startTest();
			isLookupReadable = UTIL_SObjectDescribe.isFieldAccessible(ApiIssue__c.ApiCall__c);
			isCallObjectReadable = UTIL_SObjectDescribe.isObjectAccessible(ApiCall__c.SObjectType);
			isPathReadable = UTIL_SObjectDescribe.isFieldPathReadable
					(
							ApiIssue__c.SObjectType,
							ApiIssue__c.ApiCall__c.getDescribe().getRelationshipName() + UTIL_String.DOT + ApiCall__c.Name.getDescribe().getName()
					);
			Test.stopTest();
		}

		Assert.isFalse(isCallObjectReadable, 'Expected the user not to read the call object');
		Assert.isFalse(isLookupReadable, 'Expected the platform to report the lookup to an object the user cannot read as not readable');
		Assert.isFalse(isPathReadable, 'Expected false for a path to an object the user cannot read');
	}

	/**
	 * @description The owner of a Foobar__c record can be a user or a queue (a Group), so SOQL reads the owner through
	 * the shared Name record. A user who can read the owner field asks about the owner's Alias. The answer is true: the
	 * path goes on through the Name record only, which is not checked as an object.
	 *
	 * Alias is chosen because only the walk through the Name record can give true: the Name record and User have an
	 * Alias field, and Group has none. A walk through User and Group would give false. The test first checks these
	 * facts by describe.
	 *
	 * @see UTIL_SObjectDescribe.isFieldPathReadable
	 */
	@IsTest
	private static void shouldAllowANamePathThroughALookupToSeveralObjects()
	{
		Boolean isPathReadable;
		DescribeFieldResult ownerDescribe = Foobar__c.OwnerId.getDescribe();

		Assert.isTrue(ownerDescribe.isNamePointing(), 'Expected the owner of a Foobar__c record to be read through the Name record');
		Assert.isTrue(ownerDescribe.getReferenceTo().contains(User.SObjectType), 'Expected the owner of a Foobar__c record to point to User');
		Assert.isTrue(ownerDescribe.getReferenceTo().contains(Group.SObjectType), 'Expected the owner of a Foobar__c record to point to Group');
		Assert.isNotNull(UTIL_SObjectDescribe.getDescribe(Schema.Name.SObjectType).getField(ALIAS_FIELD_NAME), 'Expected the Name record to have an Alias field');
		Assert.isNull(UTIL_SObjectDescribe.getDescribe(Group.SObjectType).getField(ALIAS_FIELD_NAME), 'Expected Group to have no Alias field');

		System.runAs(insertFoobarUserWhoCannotRead(Foobar__c.Email__c))
		{
			Test.startTest();
			isPathReadable = UTIL_SObjectDescribe.isFieldPathReadable(Foobar__c.SObjectType, OWNER_RELATIONSHIP_NAME + UTIL_String.DOT + ALIAS_FIELD_NAME);
			Test.stopTest();
		}

		Assert.isTrue(isPathReadable, 'Expected true for the Alias of the owner, read through the Name record');
	}

	/**
	 * @description A path through a relationship Foobar__c does not have, or a field it does not have, gives false and
	 * no error. A null object or a blank path gives false too.
	 *
	 * @see UTIL_SObjectDescribe.isFieldPathReadable
	 */
	@IsTest
	private static void shouldRefuseAnUnknownRelationship()
	{
		Boolean isUnknownRelationshipReadable;
		Boolean isUnknownFieldReadable;
		Boolean isNullObjectReadable;
		Boolean isBlankPathReadable;

		System.runAs(insertFoobarUserWhoCannotRead(Foobar__c.Email__c))
		{
			Test.startTest();
			isUnknownRelationshipReadable = UTIL_SObjectDescribe.isFieldPathReadable
					(
							Foobar__c.SObjectType,
							UNKNOWN_RELATIONSHIP_NAME + UTIL_String.DOT + SEL_Foobar.FIELD_NAME
					);
			isUnknownFieldReadable = UTIL_SObjectDescribe.isFieldPathReadable(Foobar__c.SObjectType, UNKNOWN_FIELD_NAME);
			isNullObjectReadable = UTIL_SObjectDescribe.isFieldPathReadable(null, SEL_Foobar.FIELD_NAME);
			isBlankPathReadable = UTIL_SObjectDescribe.isFieldPathReadable(Foobar__c.SObjectType, UTIL_String.EMPTY);
			Test.stopTest();
		}

		Assert.isFalse(isUnknownRelationshipReadable, 'Expected false for a relationship the object does not have');
		Assert.isFalse(isUnknownFieldReadable, 'Expected false for a field the object does not have');
		Assert.isFalse(isNullObjectReadable, 'Expected false for a null object');
		Assert.isFalse(isBlankPathReadable, 'Expected false for a blank path');
	}

	/**
	 * @description Saves a Standard User who can read Foobar__c records and every field of it except one. It then
	 * clears the stored describes, so that no describe made as the administrator is still in memory when the test
	 * switches to the new user.
	 *
	 * @param hiddenField The one Foobar__c field the user cannot read.
	 *
	 * @return The saved user.
	 */
	private static User insertFoobarUserWhoCannotRead(SObjectField hiddenField)
	{
		User user = TST_Factory.insertUserWithOneHiddenField
				(
						SEL_Profile.PROFILE_STANDARD_USER,
						new List<SObjectType> {Foobar__c.SObjectType},
						READ_ONLY_PERMISSIONS,
						hiddenField
				);
		UTIL_SObjectDescribe.flushCache();
		return user;
	}

	/**
	 * @description Saves a Standard User who has the given object permissions on Foobar__c and can read and edit every
	 * field of it except Email__c.
	 *
	 * @param permissionFields The object permission fields to turn on, for example ObjectPermissions.PermissionsRead.
	 *
	 * @return The saved user.
	 */
	private static User insertFoobarUser(List<SObjectField> permissionFields)
	{
		return TST_Factory.insertUserWithOneHiddenField
				(
						SEL_Profile.PROFILE_STANDARD_USER,
						new List<SObjectType> {Foobar__c.SObjectType},
						permissionFields,
						Foobar__c.Email__c
				);
	}

	/**
	 * @description A class used only by these tests. Its constructor takes no arguments and records that it ran, so a
	 * test can check that looking up its name did not create an instance of it.
	 */
	public class ConstructorRecorder
	{
		/**
		 * @description Records that the constructor ran.
		 */
		public ConstructorRecorder()
		{
			hasRecorderConstructorRun = true;
		}
	}
}