// SPDX-License-Identifier: Apache-2.0
/**
 * @description Validates the SObject metadata controller methods against the Foobar__c object.
 *
 * @see CTRL_SObjectInformation
 *
 * @author Jason van Beukering
 *
 * @group Controllers
 *
 * @date February 2026, December 2026
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest(seeAllData=false isParallel=true)
private class CTRL_SObjectInformation_TEST
{
	/**
	 * @description The object used for all metadata assertions.
	 */
	private static final String TARGET_OBJECT = SEL_Foobar.OBJECT_NAME;
	/**
	 * @description An object name, shaped like the name of a custom object, that finds no object in the org.
	 */
	private static final String UNKNOWN_OBJECT_NAME = UTIL_Random.randomName() + '__c';

	/**
	 * @description Verifies all fields are returned for the target object. It runs as a user who can read the Foobar
	 * object and every field of it except the email field.
	 */
	@IsTest
	private static void shouldReturnAllFieldMetadata()
	{
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> fields;

		System.runAs(insertUserWhoCannotReadOneFoobarField(Foobar__c.Email__c))
		{
			Test.startTest();
			fields = CTRL_SObjectInformation.getSObjectAllFieldsInformation(TARGET_OBJECT);
			Test.stopTest();
		}

		Assert.isTrue(fields.keySet().size() > 1, 'Should return multiple fields');
		Assert.isNotNull(fields.get('Name'), 'Name field should be present');
	}

	/**
	 * @description Verifies a specific field is returned with correct metadata. It runs as a user who can read the
	 * Foobar object and every field of it except the email field.
	 */
	@IsTest
	private static void shouldReturnRequestedFieldMetadata()
	{
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> fields;

		System.runAs(insertUserWhoCannotReadOneFoobarField(Foobar__c.Email__c))
		{
			Test.startTest();
			fields = CTRL_SObjectInformation.getSObjectFieldInformation(TARGET_OBJECT, new List<String> {'Name'});
			Test.stopTest();
		}

		UTIL_SObjectDescribe.DTO_FieldInformation nameField = fields.get('Name');
		Assert.isNotNull(nameField, 'Name field should be included');
	}

	/**
	 * @description Verifies null is returned when objectName is blank. It runs as a user who can read the Foobar object
	 * and every field of it except the email field.
	 */
	@IsTest
	private static void shouldReturnNullForBlankObjectName()
	{
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> result;

		System.runAs(insertUserWhoCannotReadOneFoobarField(Foobar__c.Email__c))
		{
			Test.startTest();
			result = CTRL_SObjectInformation.getSObjectFieldInformation('', new List<String> {'Name'});
			Test.stopTest();
		}

		Assert.isNull(result, 'Should return null for blank objectName');
	}

	/**
	 * @description Verifies lookup fields include the referenced object API name and non-existent fields are silently
	 * skipped. It runs as a user who can read the Foobar object and every field of it except the email field.
	 */
	@IsTest
	private static void shouldReturnLookupFieldAndSkipNonExistent()
	{
		String lookupFieldName = SEL_Foobar.FIELD_LOOKUP;
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> fields;

		System.runAs(insertUserWhoCannotReadOneFoobarField(Foobar__c.Email__c))
		{
			Test.startTest();
			fields = CTRL_SObjectInformation.getSObjectFieldInformation(TARGET_OBJECT, new List<String> {lookupFieldName, 'NonExistentField__x'});
			Test.stopTest();
		}

		Assert.areEqual(1, fields.size(), 'Non-existent field should be skipped');
		UTIL_SObjectDescribe.DTO_FieldInformation lookupField = fields.get(lookupFieldName);
		Assert.isNotNull(lookupField, 'Lookup field should be included');
		Assert.areEqual('REFERENCE', lookupField.fieldType, 'Field type should be REFERENCE');
		Assert.isNotNull(lookupField.lookupObjectApiName, 'Lookup object API name should be populated');
	}

	/**
	 * @description Verifies record type count matches the describe result. It runs as a user who can read the Foobar
	 * object and every field of it except the email field.
	 */
	@IsTest
	private static void shouldReturnRecordTypes()
	{
		List<CTRL_SObjectInformation.DTO_RecordTypeInformation> recordTypes;

		System.runAs(insertUserWhoCannotReadOneFoobarField(Foobar__c.Email__c))
		{
			Test.startTest();
			recordTypes = CTRL_SObjectInformation.getRecordTypes(TARGET_OBJECT);
			Test.stopTest();
		}

		Integer expected = UTIL_SObjectDescribe.getDescribe(Foobar__c.SObjectType).getDescribe().recordTypeInfos.size();
		Assert.areEqual(expected, recordTypes.size(), 'Record type count should match describe');
	}

	/**
	 * @description A user who cannot read the Foobar object asks for the details of all its fields. The answer is an
	 * empty map, so the user learns nothing about the object's fields.
	 */
	@IsTest
	private static void shouldReturnNoFieldsForAnObjectTheUserCannotRead()
	{
		User userWhoCannotReadFoobars = insertUserWhoCannotReadFoobars();
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> fields;

		System.runAs(userWhoCannotReadFoobars)
		{
			Test.startTest();
			fields = CTRL_SObjectInformation.getSObjectAllFieldsInformation(TARGET_OBJECT);
			Test.stopTest();
		}

		Assert.isTrue(fields.isEmpty(), 'Expected no field details for an object the user cannot read, got ' + fields.keySet());
	}

	/**
	 * @description A user who cannot read the Foobar object asks for the details of two named fields. The answer is an
	 * empty map, so the user cannot even learn whether those fields exist.
	 */
	@IsTest
	private static void shouldReturnNoNamedFieldsForAnObjectTheUserCannotRead()
	{
		User userWhoCannotReadFoobars = insertUserWhoCannotReadFoobars();
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> fields;

		System.runAs(userWhoCannotReadFoobars)
		{
			Test.startTest();
			fields = CTRL_SObjectInformation.getSObjectFieldInformation(TARGET_OBJECT, new List<String> {SEL_Foobar.FIELD_NAME, SEL_Foobar.FIELD_EMAIL});
			Test.stopTest();
		}

		Assert.isTrue(fields.isEmpty(), 'Expected no field details for an object the user cannot read, got ' + fields.keySet());
	}

	/**
	 * @description A user who cannot read the Foobar object asks for its record types. The answer is an empty list,
	 * although the object always has at least its default record type.
	 */
	@IsTest
	private static void shouldReturnNoRecordTypesForAnObjectTheUserCannotRead()
	{
		User userWhoCannotReadFoobars = insertUserWhoCannotReadFoobars();
		List<CTRL_SObjectInformation.DTO_RecordTypeInformation> recordTypes;

		System.runAs(userWhoCannotReadFoobars)
		{
			Test.startTest();
			recordTypes = CTRL_SObjectInformation.getRecordTypes(TARGET_OBJECT);
			Test.stopTest();
		}

		Assert.isTrue(recordTypes.isEmpty(), 'Expected no record types for an object the user cannot read, got ' + recordTypes.size());
	}

	/**
	 * @description A user who can read the Foobar object, but not its email field, asks for the details of all its
	 * fields. The email field is left out, and the fields the user can read are still there.
	 */
	@IsTest
	private static void shouldLeaveOutAFieldTheUserCannotRead()
	{
		User userWhoCannotReadEmail = insertUserWhoCannotReadOneFoobarField(Foobar__c.Email__c);
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> fields;

		System.runAs(userWhoCannotReadEmail)
		{
			Test.startTest();
			fields = CTRL_SObjectInformation.getSObjectAllFieldsInformation(TARGET_OBJECT);
			Test.stopTest();
		}

		Assert.isFalse(fields.containsKey(SEL_Foobar.FIELD_EMAIL), 'Expected the email field the user cannot read to be left out');
		Assert.isTrue(fields.containsKey(SEL_Foobar.FIELD_NAME), 'Expected the name field the user can read to be returned');
		Assert.isTrue(fields.containsKey(SEL_Foobar.FIELD_PHONE), 'Expected the phone field the user can read to be returned');
	}

	/**
	 * @description A user who can read the Foobar object, but not its email field, asks for the details of the name
	 * field and the email field. Only the name field comes back.
	 */
	@IsTest
	private static void shouldLeaveOutANamedFieldTheUserCannotRead()
	{
		User userWhoCannotReadEmail = insertUserWhoCannotReadOneFoobarField(Foobar__c.Email__c);
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> fields;

		System.runAs(userWhoCannotReadEmail)
		{
			Test.startTest();
			fields = CTRL_SObjectInformation.getSObjectFieldInformation(TARGET_OBJECT, new List<String> {SEL_Foobar.FIELD_NAME, SEL_Foobar.FIELD_EMAIL});
			Test.stopTest();
		}

		Assert.areEqual(new Set<String> {SEL_Foobar.FIELD_NAME}, fields.keySet(), 'Expected only the name field, which the user can read');
	}

	/**
	 * @description A user who cannot read the Foobar object asks all three methods about an object name that finds no
	 * object. Each answer is empty, the same as the answers for the Foobar object in the tests above, so the answer
	 * does not tell a hidden object from one that does not exist.
	 */
	@IsTest
	private static void shouldAnswerAnUnknownObjectAsAnUnreadableOne()
	{
		User userWhoCannotReadFoobars = insertUserWhoCannotReadFoobars();
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> allFields;
		Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> namedFields;
		List<CTRL_SObjectInformation.DTO_RecordTypeInformation> recordTypes;

		System.runAs(userWhoCannotReadFoobars)
		{
			Test.startTest();
			allFields = CTRL_SObjectInformation.getSObjectAllFieldsInformation(UNKNOWN_OBJECT_NAME);
			namedFields = CTRL_SObjectInformation.getSObjectFieldInformation(UNKNOWN_OBJECT_NAME, new List<String> {SEL_Foobar.FIELD_NAME});
			recordTypes = CTRL_SObjectInformation.getRecordTypes(UNKNOWN_OBJECT_NAME);
			Test.stopTest();
		}

		Assert.isTrue(allFields.isEmpty(), 'Expected no field details for a name that finds no object, got ' + allFields.keySet());
		Assert.isTrue(namedFields.isEmpty(), 'Expected no named field details for a name that finds no object, got ' + namedFields.keySet());
		Assert.isTrue(recordTypes.isEmpty(), 'Expected no record types for a name that finds no object, got ' + recordTypes.size());
	}

	/**
	 * @description A blank object name gives a null pointer error, not an empty answer. A blank name is not answered as an
	 * object the user cannot read.
	 */
	@IsTest
	private static void shouldKeepTheErrorForABlankObjectName()
	{
		try
		{
			CTRL_SObjectInformation.getSObjectAllFieldsInformation(UTIL_String.EMPTY);
			Assert.fail('Expected an error for a blank object name');
		}
		catch(Exception caught)
		{
			Assert.isInstanceOfType(caught, NullPointerException.class, 'Expected a null pointer error for a blank object name, not an empty answer');
		}
	}

	/**
	 * @description Saves a user on the Minimum Access profile with no permission set, so the user cannot read the
	 * Foobar object. It then clears the stored describes, so that no describe made as the administrator is still in
	 * memory when the test switches to the new user.
	 *
	 * @return The saved user.
	 */
	private static User insertUserWhoCannotReadFoobars()
	{
		User user = TST_Factory.insertUser(SEL_Profile.PROFILE_MINIMUM_ACCESS);
		UTIL_SObjectDescribe.flushCache();
		return user;
	}

	/**
	 * @description Saves a user on the Minimum Access profile with a new permission set that gives read on the Foobar
	 * object and on every one of its fields except one. It then clears the stored describes, so that no describe made
	 * as the administrator is still in memory when the test switches to the new user.
	 *
	 * @param hiddenField The one Foobar field the user cannot read.
	 *
	 * @return The saved user.
	 */
	private static User insertUserWhoCannotReadOneFoobarField(SObjectField hiddenField)
	{
		User user = TST_Factory.insertUserWithOneHiddenField
				(
						SEL_Profile.PROFILE_MINIMUM_ACCESS,
						new List<SObjectType> {Foobar__c.SObjectType},
						new List<SObjectField> {ObjectPermissions.PermissionsRead},
						hiddenField
				);
		UTIL_SObjectDescribe.flushCache();
		return user;
	}
}