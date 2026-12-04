// SPDX-License-Identifier: Apache-2.0
/**
 * @description Test class related to the CTRL_FieldSet
 *
 * @see CTRL_FieldSet
 *
 * @author Jason van Beukering
 *
 * @group Controllers
 *
 * @date February 2026, December 2026
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs,PMD.CognitiveComplexity')
@IsTest(seeAllData=false isParallel=false)
private class CTRL_FieldSet_TEST
{
	/**
	 * @description The field set names the tests ask for on the Foobar object: two that exist and one random name
	 * that does not, so the tests also prove that an unknown field set is skipped instead of causing an error.
	 */
	private static final List<String> FOOBAR_FIELD_SETS = new List<String>
	{
			SEL_Foobar.FIELDSET_AUDIT,
			SEL_Foobar.FIELDSET_PERSON,
			UTIL_Random.randomName() //This invalid field set name is added to check that it is ignored
	};

	/**
	 * @description Company name given to the admin user created in the test setup. It is unique to this class, so
	 * getTestAdmin can find that one user again by company name.
	 */
	private static final String TEST_ADMIN_COMPANY = 'CTRL_FieldSet_TEST-admin';
	/**
	 * @description Failure message shown when the controller returns an object or field API name that differs from
	 * the one the test expects.
	 */
	private static final String ERROR_API_NAMES_MISMATCH = 'Api Names do not match';
	/**
	 * @description Failure message shown when one value on a returned field set member (label, type, value,
	 * required marker and so on) differs from what the field set describe says.
	 */
	private static final String ERROR_MEMBER_INCORRECT = 'Dto member information is incorrect';
	/**
	 * @description Failure message shown when the controller returns nothing for a field set that is known to have
	 * fields.
	 */
	private static final String ERROR_NO_FIELDS_FOUND_AS_EXPECTED = 'No field was found in the Foobar fieldSet.';
	/**
	 * @description Failure message shown when the field set group record the controller returns is not the mocked
	 * custom metadata record the test registered.
	 */
	private static final String ERROR_NO_RECORDS_FOUND_AS_EXPECTED = 'Custom Metadata record not found as expected';
	/**
	 * @description The path of the Person field set member that reaches the email field of the related Foobar through
	 * the lookup field, such as `Lookup__r.Email__c`.
	 */
	private static final String LOOKUP_EMAIL_PATH = Foobar__c.Lookup__c.getDescribe().getRelationshipName() + UTIL_String.DOT + SEL_Foobar.FIELD_EMAIL;
	/**
	 * @description The object permission that lets a test user read Foobar records and nothing more.
	 */
	private static final List<SObjectField> READ_PERMISSION = new List<SObjectField> {ObjectPermissions.PermissionsRead};
	/**
	 * @description An object name, shaped like the name of a custom object, that finds no object in the org.
	 */
	private static final String UNKNOWN_OBJECT_NAME = UTIL_Random.randomName() + '__c';

	/**
	 * @description Creates a dedicated test admin user so System.runAs in each test starts a fresh
	 * permission-evaluation context, bypassing the synthetic-org permission-cache staleness issue
	 * that affected mutating the running user's permissionSet mid-transaction.
	 */
	@TestSetup
	private static void setupTestAdmin()
	{
		TST_Factory.newUserWithPermissionSet
				(
						SEL_Profile.PROFILE_SYSTEM_ADMIN,
						TEST_ADMIN_COMPANY,
						SEL_PermissionSet.ADMIN_PERMISSION_SET_API_NAME
				);
	}

	/**
	 * @description The controller returns the API names of the field set group object and of its default active
	 * sections field, the pair a component needs to refer to that field. The test looks both names up through the
	 * describe wrapper and checks that they resolve to the FieldSetGroup__mdt type and to its DefaultActiveSections__c
	 * field, so a name that is wrong, or that names a field the object does not have, fails here.
	 *
	 * @see CTRL_FieldSet.getDefaultActiveSectionsField
	 */
	@IsTest
	private static void getDefaultActiveSectionsField()
	{
		System.runAs(getTestAdmin())
		{
			CTRL_FieldSet.DTO_FieldSetGroupApiNames dtoImport = CTRL_FieldSet.getDefaultActiveSectionsField();

			assertNamesResolveTo(FieldSetGroup__mdt.DefaultActiveSections__c, dtoImport);
		}
	}

	/**
	 * @description The controller returns the API names of the field set group object and of its field set API names
	 * field, the pair a component needs to refer to that field. The test looks both names up through the describe
	 * wrapper and checks that they resolve to the FieldSetGroup__mdt type and to its FieldSetApiNames__c field, so a
	 * name that is wrong, or that names a field the object does not have, fails here.
	 *
	 * @see CTRL_FieldSet.getFieldSetApiNamesField
	 */
	@IsTest
	private static void getFieldSetApiNamesField()
	{
		System.runAs(getTestAdmin())
		{
			CTRL_FieldSet.DTO_FieldSetGroupApiNames dtoImport = CTRL_FieldSet.getFieldSetApiNamesField();

			assertNamesResolveTo(FieldSetGroup__mdt.FieldSetApiNames__c, dtoImport);
		}
	}

	/**
	 * @description Checks that the object and field API names the controller returned resolve, through the describe
	 * wrapper, to the FieldSetGroup__mdt type and to the expected field on it. The field name is looked up exactly as
	 * returned, with no namespace added, so the name a component receives is one the object really has.
	 *
	 * @param expectedField The FieldSetGroup__mdt field the returned names must point at.
	 * @param dtoImport The object and field API names the controller returned.
	 */
	private static void assertNamesResolveTo(SObjectField expectedField, CTRL_FieldSet.DTO_FieldSetGroupApiNames dtoImport)
	{
		SObjectType returnedType = UTIL_SObjectDescribe.getSObjectTypeByName(dtoImport.objectApiName);
		Assert.areEqual(FieldSetGroup__mdt.SObjectType, returnedType, ERROR_API_NAMES_MISMATCH + ': expected the object name to resolve to FieldSetGroup__mdt, got '
				+ dtoImport.objectApiName);

		SObjectField returnedField = UTIL_SObjectDescribe.getDescribe(FieldSetGroup__mdt.SObjectType).getField(dtoImport.fieldApiName, false);
		Assert.areEqual(expectedField, returnedField, ERROR_API_NAMES_MISMATCH + ': expected the field name to resolve to ' + expectedField + ', got '
				+ dtoImport.fieldApiName);
	}

	/**
	 * @description Will check if all of the fields are retrieved from the field set for FooBar object Id
	 *
	 * @see CTRL_FieldSet.getFieldSetsForRecord
	 */
	@IsTest
	private static void getFieldSetsForRecord()
	{
		System.runAs(getTestAdmin())
		{
			TST_Factory.insertFoobars(FOOBAR_FIELD_SETS.size());

			Map<String, FieldSet> fieldSetMap = UTIL_SObjectDescribe.getDescribe(SEL_Foobar.OBJECT_NAME).getFieldSetsMap();
			List<Foobar__c> foundFoobars = getAll(fieldSetMap);

			Map<Id, List<String>> requestMap = new Map<Id, List<String>>();
			for(Integer i = 0; i < foundFoobars.size(); i++)
			{
				requestMap.put(foundFoobars[i].Id, new List<String> {FOOBAR_FIELD_SETS[i]});
			}

			//This will check that this record is ignored as no fieldset names were provided
			requestMap.put(UTIL_Random.randomId(Foobar__c.SObjectType), null);
			//This will check that this record is ignored as the object doesn't have any fieldset
			requestMap.put(UTIL_Random.randomId(EmailTemplate.SObjectType), FOOBAR_FIELD_SETS);

			fieldSetMap = UTIL_SObjectDescribe.getDescribe(LogEntry__c.SObjectType).getFieldSetsMap();
			FieldSet foundFieldSet = fieldSetMap.get(SEL_LogEntry.FIELD_SET_TEST);

			Assert.isNotNull(foundFieldSet, 'Fieldset for Log Entry missing');

			LogEntry__c logEntry = TST_Factory.insertLogEntry();
			SObject foundLogEntry = QRY_Builder.selectFrom(LogEntry__c.SObjectType)
					.fields(new List<String>(getQueryFieldNames(foundFieldSet.fields)))
					.condition('Id').equals(logEntry.Id)
					.getFirst();

			//This will check a separate query will be run for different object
			requestMap.put(foundLogEntry.Id, new List<String> {SEL_LogEntry.FIELD_SET_TEST});

			Test.startTest();

			Map<Id, Map<String, List<CTRL_FieldSet.DTO_FieldSetMember>>> fieldSetsByRecordId = CTRL_FieldSet.getFieldSetsForRecord(requestMap);
			Assert.areEqual(2, UTIL_Limits.soqlQueries().used(), 'Only expected a query to be generated for each object type');

			Test.stopTest();

			assertFieldSetInformationCorrect(foundFoobars, fieldSetsByRecordId);
		}
	}

	/**
	 * @description Will query all foobars using the fields from the field sets
	 *
	 * @param fieldSetMap A map of fieldset by name
	 *
	 * @return A list of found items
	 */
	private static List<Foobar__c> getAll(Map<String, FieldSet> fieldSetMap)
	{
		Set<String> allFoobarFields = new Set<String>();

		for(String fieldsetName : FOOBAR_FIELD_SETS)
		{
			FieldSet foundFieldSet = fieldSetMap.get(fieldsetName);
			if(foundFieldSet != null)
			{
				//Ensures we query all the foobar fields need based on the field sets provided
				allFoobarFields.addAll(getQueryFieldNames(foundFieldSet.fields));
			}
		}

		return QRY_Builder.selectFrom(Foobar__c.SObjectType).fields(new List<String>(allFoobarFields)).toList();
	}

	/**
	 * @description Gives the field names a test query reads to set up its records for a field set: the path of each
	 * member and, for a lookup member, the path to the related record's name, such as `Owner.Name`. The test runs as an
	 * administrator, who can read every one of them.
	 *
	 * @param members The members of the field set.
	 *
	 * @return The field names to query.
	 */
	private static Set<String> getQueryFieldNames(List<FieldSetMember> members)
	{
		Set<String> fieldNames = new Set<String>();

		for(FieldSetMember member : members)
		{
			fieldNames.add(member.getFieldPath());

			if(UTIL_SObjectDescribe.isLookupFieldType(member.getType()))
			{
				String relationshipName = member.getSObjectField().getDescribe().getRelationshipName();
				fieldNames.add(relationshipName + UTIL_String.DOT + User.Name.getDescribe().getName());
			}
		}

		return fieldNames;
	}

	/**
	 * @description Will check that the field set information returned is correct
	 *
	 * @param foundFoobars The foobars for which field values were requested
	 * @param fieldSetsByRecordId The field set and field values
	 */
	private static void assertFieldSetInformationCorrect(List<Foobar__c> foundFoobars, Map<Id, Map<String, List<CTRL_FieldSet.DTO_FieldSetMember>>> fieldSetsByRecordId)
	{
		Assert.isFalse(fieldSetsByRecordId.isEmpty(), ERROR_NO_FIELDS_FOUND_AS_EXPECTED);

		//Since one of the field set names is invalid, one of the requests won't have results returned but results set includes fields for LogEntry record
		Assert.areEqual(foundFoobars.size() - 1, fieldSetsByRecordId.size() - 1, 'Incorrect number of records returned');

		for(Integer i = 0; i < fieldSetsByRecordId.size(); i++)
		{
			SObject foundObject = foundFoobars[i];

			Map<String, List<CTRL_FieldSet.DTO_FieldSetMember>> fieldSetMemberMap = fieldSetsByRecordId.get(foundObject.Id);

			//For one of the foobars created there will be no results returned as the fieldset name provided is invalid
			if(fieldSetMemberMap == null)
			{
				continue;
			}

			assertDtoMemberCorrect
					(
							foundObject,
							UTIL_SObjectDescribe.getObjectNameFromType(foundObject.getSObjectType()),
							FOOBAR_FIELD_SETS[i],
							fieldSetMemberMap.get(FOOBAR_FIELD_SETS[i])
					);
		}
	}

	/**
	 * @description Checks that the members are correct for the given fieldset
	 *
	 * @param anObject The SObject for which the fieldset was requested
	 * @param objectName The name of the object to check
	 * @param fieldsetName The name of the fieldset to check
	 * @param fieldSetMembers The Dto members that were returned
	 */
	private static void assertDtoMemberCorrect(SObject anObject, String objectName, String fieldsetName, List<CTRL_FieldSet.DTO_FieldSetMember> fieldSetMembers)
	{
		Assert.isNotNull(fieldSetMembers, 'No fieldset members returned');

		FieldSet foundFieldSet = UTIL_SObjectDescribe.getDescribe(objectName).getFieldSetsMap().get(fieldsetName);

		Assert.areEqual(foundFieldSet.fields.size(), fieldSetMembers.size(), 'Incorrect number of members');

		for(Integer j = 0; j < foundFieldSet.fields.size(); j++)
		{
			FieldSetMember member = foundFieldSet.fields[j];

			CTRL_FieldSet.DTO_FieldSetMember dtoMember = fieldSetMembers[j];

			Assert.areEqual(SEL_Foobar.OBJECT_NAME, dtoMember.objectName, ERROR_MEMBER_INCORRECT);
			Assert.areEqual(UTIL_SObject.getFieldValue(anObject, member.fieldPath), dtoMember.fieldValue, ERROR_MEMBER_INCORRECT);
			Assert.areEqual(foundFieldSet.label, dtoMember.fieldSetName, ERROR_MEMBER_INCORRECT);
			Assert.areEqual(UTIL_System.getNamespacePrefix(foundFieldSet.nameSpace) + foundFieldSet.name, dtoMember.fieldSetAPIName, ERROR_MEMBER_INCORRECT);
			Assert.areEqual(member.dbRequired || member.required, dtoMember.isRequired, ERROR_MEMBER_INCORRECT);
			Assert.areEqual(member.fieldPath, dtoMember.fieldAPIName, ERROR_MEMBER_INCORRECT);
			Assert.areEqual(member.label, dtoMember.fieldLabel, ERROR_MEMBER_INCORRECT);
			Assert.areEqual(member.type.name(), dtoMember.fieldType, ERROR_MEMBER_INCORRECT);
		}
	}

	/**
	 * @description Will check if all of the fields are retrieved from the field set for FooBar object Name
	 *
	 * @see CTRL_FieldSet.getFieldSetsForObject
	 */
	@IsTest
	private static void getFieldSetsForObject()
	{
		System.runAs(getTestAdmin())
		{
			Map<String, List<String>> requestMap = new Map<String, List<String>>();

			requestMap.put(SEL_Foobar.OBJECT_NAME, FOOBAR_FIELD_SETS);

			Test.startTest();

			Map<String, Map<String, List<CTRL_FieldSet.DTO_FieldSetMember>>> fieldDetailsByObjectName = CTRL_FieldSet.getFieldSetsForObject(requestMap);

			Test.stopTest();

			Assert.isFalse(fieldDetailsByObjectName.isEmpty(), ERROR_NO_FIELDS_FOUND_AS_EXPECTED);
			Assert.areEqual(1, fieldDetailsByObjectName.size(), 'Only expected entry for single object');

			for(String objectName : fieldDetailsByObjectName.keySet())
			{
				Map<String, List<CTRL_FieldSet.DTO_FieldSetMember>> fieldSetMemberMap = fieldDetailsByObjectName.get(objectName);

				for(String fieldSetName : fieldSetMemberMap.keySet())
				{
					assertDtoMemberCorrect(null, objectName, fieldSetName, fieldSetMemberMap.get(fieldSetName));
				}
			}
		}
	}

	/**
	 * @description Will check if FieldSetGroup__mdt custom metadata records are retrieved as expected
	 *
	 * @see CTRL_FieldSet.findByDeveloperName
	 */
	@IsTest
	private static void findByDeveloperName()
	{
		System.runAs(getTestAdmin())
		{
			FieldSetGroup__mdt mockRecord = (FieldSetGroup__mdt)TST_Mock.of(FieldSetGroup__mdt.SObjectType)
					.withOverride(FieldSetGroup__mdt.DeveloperName, 'TestFieldSetGroup')
					.withOverride(FieldSetGroup__mdt.DefaultActiveSections__c, 'Default')
					.withOverride(FieldSetGroup__mdt.FieldSetApiNames__c, 'Default')
					.build();

			Test.startTest();

			FieldSetGroup__mdt result = CTRL_FieldSet.findByDeveloperName('TestFieldSetGroup');

			Test.stopTest();

			Assert.areEqual(mockRecord.DeveloperName, result.DeveloperName, ERROR_NO_RECORDS_FOUND_AS_EXPECTED);
		}
	}

	/**
	 * @description Checks that the controller returns the API name for the provided Id
	 *
	 * @see CTRL_FieldSet.getObjectNameFromId
	 */
	@IsTest
	private static void getObjectNameFromId()
	{
		System.runAs(getTestAdmin())
		{
			Test.startTest();

			String objectAPIName = CTRL_FieldSet.getObjectNameFromId(UTIL_Random.randomId(Foobar__c.SObjectType));

			Test.stopTest();

			Assert.areEqual(SEL_Foobar.OBJECT_NAME, objectAPIName, ERROR_API_NAMES_MISMATCH);
		}
	}

	/**
	 * @description Checks that the controller returns relevant fieldset information
	 */
	@IsTest
	private static void searchWithRecordId()
	{
		System.runAs(getTestAdmin())
		{
			TST_Factory.insertFoobars(FOOBAR_FIELD_SETS.size());

			Foobar__c foundFoobar = getAll(UTIL_SObjectDescribe.getDescribe(SEL_Foobar.OBJECT_NAME).getFieldSetsMap()).iterator().next();

			Map<String, Object> searchParameters = new Map<String, Object>();

			searchParameters.put(CTRL_FieldSet.PARAMETER_FIELD_SET_LIST, FOOBAR_FIELD_SETS);
			searchParameters.put(CTRL_FieldSet.PARAMETER_RECORD_ID, foundFoobar.Id);

			Test.startTest();

			Object searchResults = CTRL_FieldSet.search(UTIL_String.EMPTY, searchParameters);

			Test.stopTest();

			Assert.isNotNull(searchResults, 'No result object returned');

			Map<Id, Map<String, List<CTRL_FieldSet.DTO_FieldSetMember>>> fieldSetsByRecordId =
					(Map<Id, Map<String, List<CTRL_FieldSet.DTO_FieldSetMember>>>)searchResults;

			Map<String, List<CTRL_FieldSet.DTO_FieldSetMember>> fieldSetMemberMap = fieldSetsByRecordId.get(foundFoobar.Id);
			Assert.isNotNull(fieldSetMemberMap, 'No fieldset information returned');

			for(String fieldSetName : fieldSetMemberMap.keySet())
			{
				assertDtoMemberCorrect(foundFoobar, SEL_Foobar.OBJECT_NAME, fieldSetName, fieldSetMemberMap.get(fieldSetName));
			}
		}
	}

	/**
	 * @description Checks that the controller returns relevant fieldset information
	 */
	@IsTest
	private static void searchWithObjectName()
	{
		System.runAs(getTestAdmin())
		{
			Map<String, Object> searchParameters = new Map<String, Object>();

			searchParameters.put(CTRL_FieldSet.PARAMETER_FIELD_SET_LIST, FOOBAR_FIELD_SETS);
			searchParameters.put(CTRL_FieldSet.PARAMETER_OBJECT_NAME, SEL_Foobar.OBJECT_NAME);

			Test.startTest();

			Object searchResults = CTRL_FieldSet.search(UTIL_String.EMPTY, searchParameters);

			Test.stopTest();

			Assert.isNotNull(searchResults, 'No result object returned');

			Map<String, Map<String, List<CTRL_FieldSet.DTO_FieldSetMember>>> fieldSetMemberMapsByObjectName =
					(Map<String, Map<String, List<CTRL_FieldSet.DTO_FieldSetMember>>>)searchResults;

			Map<String, List<CTRL_FieldSet.DTO_FieldSetMember>> fieldSetMemberMap = fieldSetMemberMapsByObjectName.get(SEL_Foobar.OBJECT_NAME);
			Assert.isNotNull(fieldSetMemberMap, 'No fieldset information returned');

			for(String fieldSetName : fieldSetMemberMap.keySet())
			{
				assertDtoMemberCorrect(null, SEL_Foobar.OBJECT_NAME, fieldSetName, fieldSetMemberMap.get(fieldSetName));
			}
		}
	}

	/**
	 * @description Checks that the controller throws an error if parameters provided are incorrect
	 */
	@IsTest
	private static void errorFieldSetParameterNotProvided()
	{
		System.runAs(getTestAdmin())
		{
			assertCorrectErrorThrown(new Map<String, Object>(), CTRL_FieldSet.ERROR_FIELD_SET_LIST_NOT_PROVIDED);
		}
	}

	/**
	 * @description Will check that the search method fails and the correct error is thrown
	 *
	 * @param searchParameters The parameters to use
	 * @param errorMessage The expected error message
	 */
	private static void assertCorrectErrorThrown(Map<String, Object> searchParameters, String errorMessage)
	{
		Test.startTest();

		try
		{
			CTRL_FieldSet.search(UTIL_String.EMPTY, searchParameters);
			Assert.fail('Expected an exception to be thrown');
		}
		catch(Exception error)
		{
			Assert.isInstanceOfType(error, IllegalArgumentException.class, 'Incorrect Exception Thrown');
			Assert.areEqual(error.getMessage(), errorMessage, 'Incorrect Error Message');
		}

		Test.stopTest();
	}

	/**
	 * @description Checks that the controller throws an error if parameters provided are incorrect
	 */
	@IsTest
	private static void errorRecordIdParameterNotProvided()
	{
		System.runAs(getTestAdmin())
		{
			Map<String, Object> searchParameters = new Map<String, Object>();
			searchParameters.put(CTRL_FieldSet.PARAMETER_FIELD_SET_LIST, FOOBAR_FIELD_SETS);

			assertCorrectErrorThrown(searchParameters, CTRL_FieldSet.ERROR_RECORD_ID_OR_OBJECT_NAME_NOT_PROVIDED);
		}
	}

	/**
	 * @description A user who cannot read the Foobar object asks for two of its field sets by object name. The answer
	 * has no entry for the object, so the user learns nothing about its fields.
	 *
	 * @see CTRL_FieldSet.getFieldSetsForObject
	 */
	@IsTest
	private static void shouldReturnNoFieldSetsForAnObjectTheUserCannotRead()
	{
		User userWhoCannotReadFoobars = insertUserWhoCannotReadFoobars();
		Map<String, Map<String, List<CTRL_FieldSet.DTO_FieldSetMember>>> fieldSetsByObjectName;

		System.runAs(userWhoCannotReadFoobars)
		{
			Test.startTest();
			fieldSetsByObjectName = CTRL_FieldSet.getFieldSetsForObject
					(
							new Map<String, List<String>> {SEL_Foobar.OBJECT_NAME => new List<String> {SEL_Foobar.FIELDSET_PERSON, SEL_Foobar.FIELDSET_AUDIT}}
					);
			Test.stopTest();
		}

		Assert.isFalse(fieldSetsByObjectName.containsKey(SEL_Foobar.OBJECT_NAME), 'Expected no entry for an object the user cannot read');
	}

	/**
	 * @description A user who can read the Foobar object, but not its phone field, asks for the Person field set by
	 * object name. The phone field is left out of the members, and every member the user can read is still there.
	 *
	 * @see CTRL_FieldSet.getFieldSetsForObject
	 */
	@IsTest
	private static void shouldLeaveOutAFieldSetMemberTheUserCannotRead()
	{
		User userWhoCannotReadPhone = insertUserWhoCannotReadOneFoobarField(Foobar__c.Phone__c, READ_PERMISSION);
		List<CTRL_FieldSet.DTO_FieldSetMember> members;

		System.runAs(userWhoCannotReadPhone)
		{
			Test.startTest();
			members = getPersonMembersByObjectName();
			Test.stopTest();
		}

		Assert.areEqual
				(
						new Set<String> {SEL_Foobar.FIELD_NAME, SEL_Foobar.FIELD_EMAIL, LOOKUP_EMAIL_PATH},
						getFieldPaths(members),
						'Expected every member except the phone field, which the user cannot read'
				);
	}

	/**
	 * @description A user who can read the Foobar object and its email field, but not its lookup field, asks for the
	 * Person field set by object name.
	 *
	 * The member that reaches the email field of the related Foobar through the lookup
	 * is left out, because the user cannot read the lookup on the way. The members on the Foobar itself are still there.
	 *
	 * @see CTRL_FieldSet.getFieldSetsForObject
	 */
	@IsTest
	private static void shouldLeaveOutAFieldSetMemberWhosePathTheUserCannotRead()
	{
		User userWhoCannotReadLookup = insertUserWhoCannotReadOneFoobarField(Foobar__c.Lookup__c, READ_PERMISSION);
		List<CTRL_FieldSet.DTO_FieldSetMember> members;

		System.runAs(userWhoCannotReadLookup)
		{
			Test.startTest();
			members = getPersonMembersByObjectName();
			Test.stopTest();
		}

		Assert.areEqual
				(
						new Set<String> {SEL_Foobar.FIELD_NAME, SEL_Foobar.FIELD_EMAIL, SEL_Foobar.FIELD_PHONE},
						getFieldPaths(members),
						'Expected the member that goes through the lookup the user cannot read to be left out'
				);
	}

	/**
	 * @description A user who cannot read the Foobar object asks for a field set of a Foobar record. The answer has no
	 * entry for the record, and no query runs, so the user gets neither field details nor an error.
	 *
	 * @see CTRL_FieldSet.getFieldSetsForRecord
	 */
	@IsTest
	private static void shouldReturnNoFieldSetsForARecordOfAnObjectTheUserCannotRead()
	{
		User userWhoCannotReadFoobars = insertUserWhoCannotReadFoobars();
		Map<Id, Map<String, List<CTRL_FieldSet.DTO_FieldSetMember>>> fieldSetsByRecordId;
		Integer queriesUsed;

		System.runAs(userWhoCannotReadFoobars)
		{
			Test.startTest();
			fieldSetsByRecordId = CTRL_FieldSet.getFieldSetsForRecord
					(
							new Map<Id, List<String>> {UTIL_Random.randomId(Foobar__c.SObjectType) => new List<String> {SEL_Foobar.FIELDSET_PERSON}}
					);
			queriesUsed = UTIL_Limits.soqlQueries().used();
			Test.stopTest();
		}

		Assert.isTrue(fieldSetsByRecordId.isEmpty(), 'Expected no entry for a record of an object the user cannot read');
		Assert.areEqual(0, queriesUsed, 'Expected no query for a record of an object the user cannot read');
	}

	/**
	 * @description A user who can read the Foobar object, but not its email field, asks for the Person field set of a
	 * Foobar record the user owns.
	 *
	 * The email field, and the member that reaches the email field through the lookup, are
	 * left out and not read. If they were read, the query would fail, because it checks the user's field access. The
	 * members the user can read come back with the record's values.
	 *
	 * @see CTRL_FieldSet.getFieldSetsForRecord
	 */
	@IsTest
	private static void shouldLeaveOutAndNotQueryAFieldTheUserCannotRead()
	{
		User userWhoCannotReadEmail = insertUserWhoCannotReadOneFoobarField
				(
						Foobar__c.Email__c,
						new List<SObjectField> {ObjectPermissions.PermissionsRead, ObjectPermissions.PermissionsCreate}
				);
		Foobar__c foobar;
		Map<Id, Map<String, List<CTRL_FieldSet.DTO_FieldSetMember>>> fieldSetsByRecordId;

		System.runAs(userWhoCannotReadEmail)
		{
			foobar = TST_Factory.insertFoobar();

			Test.startTest();
			fieldSetsByRecordId = CTRL_FieldSet.getFieldSetsForRecord(new Map<Id, List<String>> {foobar.Id => new List<String> {SEL_Foobar.FIELDSET_PERSON}});
			Test.stopTest();
		}

		Map<String, List<CTRL_FieldSet.DTO_FieldSetMember>> membersByFieldSetName = fieldSetsByRecordId.get(foobar.Id);
		Assert.isNotNull(membersByFieldSetName, 'Expected an entry for the record the user can read');

		Map<String, CTRL_FieldSet.DTO_FieldSetMember> membersByFieldPath = new Map<String, CTRL_FieldSet.DTO_FieldSetMember>();

		for(CTRL_FieldSet.DTO_FieldSetMember member : membersByFieldSetName.get(SEL_Foobar.FIELDSET_PERSON))
		{
			membersByFieldPath.put(member.fieldAPIName, member);
		}

		Assert.areEqual
				(
						new Set<String> {SEL_Foobar.FIELD_NAME, SEL_Foobar.FIELD_PHONE},
						membersByFieldPath.keySet(),
						'Expected only the members the user can read'
				);
		Assert.areEqual(foobar.Name, membersByFieldPath.get(SEL_Foobar.FIELD_NAME).fieldValue, 'Expected the record name to be read');
		Assert.areEqual(foobar.Phone__c, membersByFieldPath.get(SEL_Foobar.FIELD_PHONE).fieldValue, 'Expected the record phone number to be read');
	}

	/**
	 * @description A user who cannot read the Foobar object asks for the object name of a Foobar record Id. The answer
	 * is null, so the Id does not reveal the object. The same user still gets the name of an object the user can read,
	 * here the User object.
	 *
	 * @see CTRL_FieldSet.getObjectNameFromId
	 */
	@IsTest
	private static void shouldReturnNoObjectNameForAnIdOfAnObjectTheUserCannotRead()
	{
		User userWhoCannotReadFoobars = insertUserWhoCannotReadFoobars();
		String foobarObjectName;
		String userObjectName;

		System.runAs(userWhoCannotReadFoobars)
		{
			Test.startTest();
			foobarObjectName = CTRL_FieldSet.getObjectNameFromId(UTIL_Random.randomId(Foobar__c.SObjectType));
			userObjectName = CTRL_FieldSet.getObjectNameFromId(userWhoCannotReadFoobars.Id);
			Test.stopTest();
		}

		Assert.isNull(foobarObjectName, 'Expected no object name for an Id of an object the user cannot read, got ' + foobarObjectName);
		Assert.areEqual
				(
						UTIL_SObjectDescribe.getObjectNameFromType(User.SObjectType),
						userObjectName,
						'Expected the object name for an Id of an object the user can read'
				);
	}

	/**
	 * @description A user who cannot read the Foobar object asks for a field set of Foobar, and for the same field set
	 * of an object name that finds no object. Neither name gets an entry, so the answer does not tell a hidden object
	 * from one that does not exist.
	 *
	 * @see CTRL_FieldSet.getFieldSetsForObject
	 */
	@IsTest
	private static void shouldAnswerAnUnknownObjectAsAnUnreadableOne()
	{
		User userWhoCannotReadFoobars = insertUserWhoCannotReadFoobars();
		List<String> personFieldSet = new List<String> {SEL_Foobar.FIELDSET_PERSON};
		Map<String, Map<String, List<CTRL_FieldSet.DTO_FieldSetMember>>> fieldSetsByObjectName;

		System.runAs(userWhoCannotReadFoobars)
		{
			Test.startTest();
			fieldSetsByObjectName = CTRL_FieldSet.getFieldSetsForObject
					(
							new Map<String, List<String>> {SEL_Foobar.OBJECT_NAME => personFieldSet, UNKNOWN_OBJECT_NAME => personFieldSet}
					);
			Test.stopTest();
		}

		Assert.isTrue
				(
						fieldSetsByObjectName.isEmpty(),
						'Expected no entry for a hidden object or for a name that finds no object, got ' + fieldSetsByObjectName.keySet()
				);
	}

	/**
	 * @description The test administrator asks for the Audit field set of a Foobar record. That field set holds two
	 * lookups to the User object, so the answer shows the name of the user who created the record. The test administrator
	 * created it, so the name is the test administrator's name.
	 *
	 * @see CTRL_FieldSet.getFieldSetsForRecord
	 */
	@IsTest
	private static void shouldReturnTheNameOfAReadableLookupTarget()
	{
		User testAdmin = getTestAdmin();
		Foobar__c foobar;
		Map<Id, Map<String, List<CTRL_FieldSet.DTO_FieldSetMember>>> fieldSetsByRecordId;

		System.runAs(testAdmin)
		{
			foobar = TST_Factory.insertFoobar();

			Test.startTest();
			fieldSetsByRecordId = CTRL_FieldSet.getFieldSetsForRecord(new Map<Id, List<String>> {foobar.Id => new List<String> {SEL_Foobar.FIELDSET_AUDIT}});
			Test.stopTest();
		}

		CTRL_FieldSet.DTO_FieldSetMember createdByMember;

		for(CTRL_FieldSet.DTO_FieldSetMember member : fieldSetsByRecordId.get(foobar.Id).get(SEL_Foobar.FIELDSET_AUDIT))
		{
			if(member.fieldAPIName == String.valueOf(Foobar__c.CreatedById))
			{
				createdByMember = member;
			}
		}

		Assert.isNotNull(createdByMember, 'Expected the Audit field set to hold the member for the user who created the record');
		Assert.areEqual(testAdmin.Name, createdByMember.fieldDisplayValue, 'Expected the name of the user who created the record');
	}

	/**
	 * @description Asks the controller for the Person field set of the Foobar object, by object name, and returns its
	 * members.
	 *
	 * @return The members of the Person field set that the controller returned.
	 */
	private static List<CTRL_FieldSet.DTO_FieldSetMember> getPersonMembersByObjectName()
	{
		Map<String, Map<String, List<CTRL_FieldSet.DTO_FieldSetMember>>> fieldSetsByObjectName = CTRL_FieldSet.getFieldSetsForObject
				(
						new Map<String, List<String>> {SEL_Foobar.OBJECT_NAME => new List<String> {SEL_Foobar.FIELDSET_PERSON}}
				);

		return fieldSetsByObjectName.get(SEL_Foobar.OBJECT_NAME).get(SEL_Foobar.FIELDSET_PERSON);
	}

	/**
	 * @description Collects the field path of each member, such as `Email__c`, or `Lookup__r.Email__c` for a field
	 * reached through a lookup.
	 *
	 * @param members The field set members.
	 *
	 * @return The field paths of the members.
	 */
	private static Set<String> getFieldPaths(List<CTRL_FieldSet.DTO_FieldSetMember> members)
	{
		Set<String> fieldPaths = new Set<String>();

		for(CTRL_FieldSet.DTO_FieldSetMember member : members)
		{
			fieldPaths.add(member.fieldAPIName);
		}

		return fieldPaths;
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
	 * @description Saves a user on the Minimum Access profile with a new permission set that gives the named object
	 * permissions on the Foobar object, and read on every one of its fields except one. It then clears the stored
	 * describes, so that no describe made as the administrator is still in memory when the test switches to the new
	 * user.
	 *
	 * @param hiddenField The one Foobar field the user cannot read.
	 * @param objectPermissions The object permissions to give on the Foobar object, such as read.
	 *
	 * @return The saved user.
	 */
	private static User insertUserWhoCannotReadOneFoobarField(SObjectField hiddenField, List<SObjectField> objectPermissions)
	{
		User user = TST_Factory.insertUserWithOneHiddenField
				(
						SEL_Profile.PROFILE_MINIMUM_ACCESS,
						new List<SObjectType> {Foobar__c.SObjectType},
						objectPermissions,
						hiddenField
				);
		UTIL_SObjectDescribe.flushCache();
		return user;
	}

	/**
	 * @description Retrieves the committed test admin user set up in @TestSetup for use with
	 * System.runAs, so each test body runs with a fresh permission-evaluation context.
	 *
	 * @return The test admin User record.
	 */
	private static User getTestAdmin()
	{
		return new SEL_User().findByCompanyName(TEST_ADMIN_COMPANY);
	}
}