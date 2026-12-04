// SPDX-License-Identifier: Apache-2.0
/**
 * @description Common Controller used to get fields from Field set based on the Sobject
 *
 * @see CTRL_FieldSet_TEST
 *
 * @author Jason van Beukering
 *
 * @group Controllers
 *
 * @date February 2026, December 2026
 */
@SuppressWarnings('PMD.CognitiveComplexity,PMD.ExcessivePublicCount,PMD.AvoidBooleanMethodParameters')
public inherited sharing class CTRL_FieldSet implements IF_Search
{
	/**
	 * @description The message of the exception search throws when the search parameters carry no field set names, because there
	 * is then nothing to look up.
	 */
	@TestVisible
	private static final String ERROR_FIELD_SET_LIST_NOT_PROVIDED = '"fieldSetApiList" must be provided and must contain values.';
	/**
	 * @description The message of the exception search throws when the search parameters carry neither a record Id nor an object
	 * name, because the object that owns the field sets cannot then be worked out.
	 */
	@TestVisible
	private static final String ERROR_RECORD_ID_OR_OBJECT_NAME_NOT_PROVIDED = '"recordId" or "objectName" must be provided';
	/**
	 * @description The field a query reads on the record a lookup points to, to show that record by its name, as in
	 * `Owner.Name`.
	 */
	private static final String LOOKUP_NAME_FIELD = 'Name';
	/**
	 * @description The search parameter that carries the list of field set API names to return. Required.
	 */
	@TestVisible
	private static final String PARAMETER_FIELD_SET_LIST = 'fieldSetApiList';
	/**
	 * @description The search parameter that carries the API name of the object that owns the field sets. Read only when no record
	 * Id is supplied.
	 */
	@TestVisible
	private static final String PARAMETER_OBJECT_NAME = 'objectName';
	/**
	 * @description The search parameter that carries a record Id; the field sets are then read from that record's object. When it
	 * is present the object name parameter is ignored.
	 */
	@TestVisible
	private static final String PARAMETER_RECORD_ID = 'recordId';

	/**
	 * @description Retrieves field sets based on fieldset api name list and recordId/object name
	 *
	 * @param searchTerm searchTerm Search Term to be used for search/query (NOT USED)
	 * @param searchParameters Parameters to retrieve field sets by. 'fieldSetApiList' Required. 'recordId' or 'objectName' required, preference is given to
	 * 'recordId'.
	 *
	 * @return Field set search results
	 *
	 * @throws IllegalArgumentException If required parameters are not provided
	 */
	@SuppressWarnings('ApexUnusedDeclaration')
	@AuraEnabled(cacheable=true)
	public static Object search(Object searchTerm, Map<String, Object> searchParameters)
	{
		List<String> fieldSetNames = UTIL_List.filterStrings((List<Object>)searchParameters.get(PARAMETER_FIELD_SET_LIST));

		if(UTIL_List.isEmpty(fieldSetNames))
		{
			throw new IllegalArgumentException(ERROR_FIELD_SET_LIST_NOT_PROVIDED);
		}

		String objectName = (String)searchParameters.get(PARAMETER_OBJECT_NAME);
		String recordId = (String)searchParameters.get(PARAMETER_RECORD_ID);

		Object searchResult;

		if(String.isNotBlank(recordId))
		{
			searchResult = getFieldSetsForRecord(new Map<Id, List<String>> {recordId => fieldSetNames});
		}
		else if(String.isNotBlank(objectName))
		{
			searchResult = getFieldSetsForObject(new Map<String, List<String>> {objectName => fieldSetNames});
		}
		else
		{
			throw new IllegalArgumentException(ERROR_RECORD_ID_OR_OBJECT_NAME_NOT_PROVIDED);
		}

		return searchResult;
	}

	/**
	 * @description Returns metadata Api Names field
	 *
	 * @return JS Import Structure
	 */
	@AuraEnabled(cacheable=true)
	public static DTO_FieldSetGroupApiNames getFieldSetApiNamesField()
	{
		DTO_FieldSetGroupApiNames dtoSchemaFieldJSImport = new DTO_FieldSetGroupApiNames();

		dtoSchemaFieldJSImport.fieldApiName = SEL_FieldSetGroup.FIELD_FIELDSET_API_NAMES;
		dtoSchemaFieldJSImport.objectApiName = SEL_FieldSetGroup.OBJECT_NAME;

		return dtoSchemaFieldJSImport;
	}

	/**
	 * @description Returns metadata Active Sections field
	 *
	 * @return JS Import Structure
	 */
	@AuraEnabled(cacheable=true)
	public static DTO_FieldSetGroupApiNames getDefaultActiveSectionsField()
	{
		DTO_FieldSetGroupApiNames dtoSchemaFieldJSImport = new DTO_FieldSetGroupApiNames();

		dtoSchemaFieldJSImport.fieldApiName = SEL_FieldSetGroup.FIELD_DEFAULT_ACTIVE_SECTIONS;
		dtoSchemaFieldJSImport.objectApiName = SEL_FieldSetGroup.OBJECT_NAME;

		return dtoSchemaFieldJSImport;
	}

	/**
	 * @description Use the method to get 1 or more fieldSets for a record of a particular SObjectType.
	 * eg: When you require 2 fieldSets for an account record, and 1 fieldSet for a case record in a single call
	 * Do not use when you want 1 fieldSet for multiple records of the same SObjectType
	 *
	 * A record of an object the running user cannot read gets no entry, and no query runs for it. A member the user
	 * cannot read is left out of the answer and is not queried (see ReadableFieldSet), so the query, which checks the
	 * user's access, reads only what the user may see.
	 *
	 * For a lookup member, the query also reads the name of the related record, but only when the user can read that
	 * record's object and its name field. When the user cannot, the member is still returned, with an empty display
	 * value.
	 *
	 * @param recordIdToFieldSetListMap Map of record Id and List of fieldSets
	 *
	 * @return Map of FieldSetAPIName with List of DTO_FieldSetMembers
	 */
	@AuraEnabled(cacheable=true)
	public static Map<Id, Map<String, List<DTO_FieldSetMember>>> getFieldSetsForRecord(Map<Id, List<String>> recordIdToFieldSetListMap)
	{
		Map<Id, Set<ReadableFieldSet>> objectIdToFieldsSetMap = new Map<Id, Set<ReadableFieldSet>>();
		Map<String, Set<Id>> objectNameToIdMap = new Map<String, Set<Id>>();
		Map<String, Set<String>> objectNameToFieldsMap = new Map<String, Set<String>>();

		initialiseMaps(recordIdToFieldSetListMap, objectNameToIdMap, objectNameToFieldsMap, objectIdToFieldsSetMap);

		List<SObject> foundObjects = findObjectsById(objectNameToIdMap, objectNameToFieldsMap);

		Map<Id, Map<String, List<DTO_FieldSetMember>>> objectIdToDtoMemberMap = new Map<Id, Map<String, List<DTO_FieldSetMember>>>();

		for(SObject foundObject : foundObjects)
		{
			Set<ReadableFieldSet> foundFieldSets = objectIdToFieldsSetMap.get(foundObject.Id);

			//This situation occurs when valid object Id is passed for an object with field sets, but request is passed with invalid field set name
			if(foundFieldSets == null)
			{
				continue;
			}

			Map<String, List<DTO_FieldSetMember>> dtoMemberByFieldSetMap = objectIdToDtoMemberMap.get(foundObject.Id);

			if(dtoMemberByFieldSetMap == null)
			{
				dtoMemberByFieldSetMap = new Map<String, List<DTO_FieldSetMember>>();
				objectIdToDtoMemberMap.put(foundObject.Id, dtoMemberByFieldSetMap);
			}

			for(ReadableFieldSet foundFieldSet : foundFieldSets)
			{
				String fullyQualifiedFieldSetName = UTIL_System.getNamespacePrefix(foundFieldSet.fieldSet.nameSpace) + foundFieldSet.fieldSet.name;
				List<DTO_FieldSetMember> dtoFieldSetMembers = dtoMemberByFieldSetMap.get(fullyQualifiedFieldSetName);

				if(dtoFieldSetMembers == null)
				{
					dtoFieldSetMembers = new List<DTO_FieldSetMember>();
					dtoMemberByFieldSetMap.put(fullyQualifiedFieldSetName, dtoFieldSetMembers);
				}

				addDtoFieldSetMembers(foundFieldSet, foundObject, dtoFieldSetMembers);
			}
		}

		return objectIdToDtoMemberMap;
	}

	/**
	 * @description Will setup the maps required to get the required information from object Ids and field sets provided
	 *
	 * @param recordIdToFieldSetListMap Original request with object Ids and required field set names
	 * @param objectNameToIdMap A map of object API name to the Ids request
	 * @param objectNameToFieldsMap A map of object API name to  required fields (API name)
	 * @param objectIdToFieldsSetMap A map of original Object Ids by found FieldSets, each with the members the running
	 * user can read, worked out once per field set (will be used to populate final response)
	 */
	private static void initialiseMaps
			(
					Map<Id, List<String>> recordIdToFieldSetListMap,
					Map<String, Set<Id>> objectNameToIdMap,
					Map<String, Set<String>> objectNameToFieldsMap,
					Map<Id, Set<ReadableFieldSet>> objectIdToFieldsSetMap
			)
	{
		Map<FieldSet, ReadableFieldSet> readableFieldSets = new Map<FieldSet, ReadableFieldSet>();

		for(Id recordId : recordIdToFieldSetListMap.keySet())
		{
			List<String> fieldsetNames = recordIdToFieldSetListMap.get(recordId);

			if(UTIL_List.isEmpty(fieldsetNames))
			{
				continue;
			}

			String objectName = UTIL_SObjectDescribe.getObjectNameFromId(recordId);
			UTIL_SObjectDescribe objectDescribe = UTIL_SObjectDescribe.getDescribe(objectName);

			if(!UTIL_SObjectDescribe.isObjectAccessible(objectDescribe.getSObjectType()))
			{
				continue;
			}

			Map<String, FieldSet> fieldSetMap = objectDescribe.getFieldSetsMap();

			if(fieldSetMap == null || fieldSetMap.isEmpty())
			{
				continue;
			}

			Set<Id> recordIds = objectNameToIdMap.get(objectName);

			if(recordIds == null)
			{
				recordIds = new Set<Id>();
				objectNameToIdMap.put(objectName, recordIds);
			}

			recordIds.add(recordId);

			for(String fieldSetName : fieldsetNames)
			{
				FieldSet foundFieldset = fieldSetMap.get(fieldSetName);

				if(foundFieldset == null)
				{
					continue;
				}

				ReadableFieldSet readableFieldSet = readableFieldSets.get(foundFieldset) ?? new ReadableFieldSet(foundFieldset);
				readableFieldSets.put(foundFieldset, readableFieldSet);

				Set<String> fieldNames = objectNameToFieldsMap.get(objectName);

				if(fieldNames == null)
				{
					fieldNames = new Set<String>();
					objectNameToFieldsMap.put(objectName, fieldNames);
				}

				fieldNames.addAll(readableFieldSet.getQueryFieldNames());

				Set<ReadableFieldSet> fieldSets = objectIdToFieldsSetMap.get(recordId);

				if(fieldSets == null)
				{
					fieldSets = new Set<ReadableFieldSet>();
					objectIdToFieldsSetMap.put(recordId, fieldSets);
				}

				fieldSets.add(readableFieldSet);
			}
		}
	}

	/**
	 * @description Will retrieve all objects that have fields per original request
	 *
	 * @param objectNameToIdMap A unique list of object names and requested records
	 * @param objectNameToFieldsMap The fields per object to query
	 *
	 * @return A list of found items
	 */
	private static List<SObject> findObjectsById(Map<String, Set<Id>> objectNameToIdMap, Map<String, Set<String>> objectNameToFieldsMap)
	{
		List<SObject> foundObjects = new List<SObject>();

		for(String objectName : objectNameToIdMap.keySet())
		{
			foundObjects.addAll
					(
							QRY_Builder.selectFrom(UTIL_SObjectDescribe.getSObjectTypeByName(objectName))
									.withUserMode()
									.fields(new List<String>(objectNameToFieldsMap.get(objectName)))
									.condition('Id').isIn(UTIL_Set.toList(objectNameToIdMap.get(objectName)))
									.toList()
					);
		}
		return foundObjects;
	}

	/**
	 * @description Will add to the DTO FieldSet Member list using the record and Field Set provided. Only the members
	 * the running user can read are added (see ReadableFieldSet).
	 *
	 * @param readableFieldSet A fieldset for the given object, with the members the running user can read
	 * @param foundObject An object record
	 * @param dtoFieldSetMembers List to which to add the DTO List
	 */
	private static void addDtoFieldSetMembers(ReadableFieldSet readableFieldSet, SObject foundObject, List<DTO_FieldSetMember> dtoFieldSetMembers)
	{
		FieldSet foundFieldSet = readableFieldSet.fieldSet;

		for(FieldSetMember member : readableFieldSet.members)
		{
			DTO_FieldSetMember dtoFieldSetMember = new DTO_FieldSetMember();

			dtoFieldSetMember.fieldAPIName = member.fieldPath;
			dtoFieldSetMember.fieldLabel = member.label;
			dtoFieldSetMember.fieldSetAPIName = UTIL_System.getNamespacePrefix(foundFieldSet.nameSpace) + foundFieldSet.name;
			dtoFieldSetMember.fieldSetName = foundFieldSet.label;
			dtoFieldSetMember.fieldType = member.type.name();
			dtoFieldSetMember.fieldValue = UTIL_SObject.getFieldValue(foundObject, member.fieldPath);
			dtoFieldSetMember.isRequired = member.dbRequired || member.required;
			dtoFieldSetMember.objectName = UTIL_SObjectDescribe.getObjectNameFromType(foundFieldSet.SObjectType);
			dtoFieldSetMember.fieldDisplayValue = readableFieldSet.getDisplayValue(member, foundObject, dtoFieldSetMember.fieldValue);

			dtoFieldSetMembers.add(dtoFieldSetMember);
		}
	}

	/**
	 * @description Gives the path a query uses to read the name of the record a lookup member points to, such as
	 * `Owner.Name` for the member `OwnerId`.
	 *
	 * @param member The lookup member.
	 *
	 * @return The relationship name of the lookup, a dot, and Name.
	 */
	private static String getLookupNamePath(FieldSetMember member)
	{
		return UTIL_SObjectDescribe.getCachedFieldDescribe(member.SObjectField).relationshipName + UTIL_String.DOT + LOOKUP_NAME_FIELD;
	}

	/**
	 * @description Use the method to get 1 or more fieldSets for a specific SObjectName. An object the running user
	 * cannot read gets no entry, and a member the user cannot read is left out (see ReadableFieldSet). A name that
	 * finds no object gets no entry either, so the answer does not tell a hidden object from one that does not exist.
	 *
	 * @param objectNameToFieldSetListMap Map of object name to the field set names to return
	 *
	 * @return Map of ObjectName to Map of FieldSetAPIName with List of DTO_FieldSetMembers
	 */
	@AuraEnabled(cacheable=true)
	public static Map<String, Map<String, List<DTO_FieldSetMember>>> getFieldSetsForObject(Map<String, List<String>> objectNameToFieldSetListMap)
	{
		Map<String, Map<String, List<DTO_FieldSetMember>>> objectNameToFieldSetMap = new Map<String, Map<String, List<DTO_FieldSetMember>>>();

		for(String objectName : objectNameToFieldSetListMap.keySet())
		{
			UTIL_SObjectDescribe objectDescribe = UTIL_SObjectDescribe.getDescribe(objectName);

			if(String.isNotBlank(objectName) && !UTIL_SObjectDescribe.isObjectAccessible(objectDescribe?.getSObjectType()))
			{
				continue;
			}

			Map<String, List<DTO_FieldSetMember>> memberByFieldSetMap = objectNameToFieldSetMap.get(objectName);

			if(memberByFieldSetMap == null)
			{
				memberByFieldSetMap = new Map<String, List<DTO_FieldSetMember>>();
				objectNameToFieldSetMap.put(objectName, memberByFieldSetMap);
			}

			Map<String, FieldSet> fieldSetByNameMap = objectDescribe.getFieldSetsMap();

			List<String> fieldSetNames = objectNameToFieldSetListMap.get(objectName);

			for(String fieldSetName : fieldSetNames)
			{
				FieldSet foundFieldSet = fieldSetByNameMap.get(fieldSetName);

				if(foundFieldSet == null)
				{
					continue;
				}

				List<DTO_FieldSetMember> dtoFieldSetMembers = memberByFieldSetMap.get(fieldSetName);

				if(dtoFieldSetMembers == null)
				{
					dtoFieldSetMembers = new List<DTO_FieldSetMember>();
					memberByFieldSetMap.put(fieldSetName, dtoFieldSetMembers);
				}

				addDtoFieldSetMembers(new ReadableFieldSet(foundFieldSet), null, dtoFieldSetMembers);
			}
		}

		return objectNameToFieldSetMap;
	}

	/**
	 * @description This method is used to get the map of custom metadata developer name to custom metadata record which has the fieldSets information
	 *
	 * @param developerName The developerName of custom metadata
	 *
	 * @return Map of DeveloperName to the CustomMetadata record
	 */
	@AuraEnabled(cacheable=true)
	public static FieldSetGroup__mdt findByDeveloperName(String developerName)
	{
		return new SEL_FieldSetGroup().findByDeveloperName(developerName);
	}

	/**
	 * @description Retrieves SObject API name using a record Id. When the running user cannot read the object of the
	 * record, the answer is null, so the Id does not reveal the name of an object the user cannot see.
	 *
	 * @param recordId Record Id to obtain information about
	 *
	 * @return SObject API Name, or null when the running user cannot read that object
	 */
	@AuraEnabled(cacheable=true)
	public static String getObjectNameFromId(Id recordId)
	{
		return UTIL_SObjectDescribe.isObjectAccessible(recordId?.getSobjectType()) ? UTIL_SObjectDescribe.getObjectNameFromId(recordId) : null;
	}

	/**
	 * @description One field set as the running user may read it: the members the user can read, and the field names
	 * a query reads for them. It is worked out once for each field set in a call, and then used for every record that
	 * asks for that field set.
	 *
	 * A member is a field on the field set's object, such as `Email__c`, or a field reached through one or more
	 * lookups, such as `Lookup__r.Email__c`. A path through lookups is checked by UTIL_SObjectDescribe.isFieldPathReadable,
	 * which follows the same path rule as the query builder.
	 *
	 * Each check asks the platform again for the running user, because a stored describe answers for the user who first
	 * asked for it.
	 */
	private inherited sharing class ReadableFieldSet
	{
		/**
		 * @description The field set.
		 */
		private final FieldSet fieldSet;
		/**
		 * @description The members of the field set that the running user can read, in the field set's order.
		 */
		private final List<FieldSetMember> members = new List<FieldSetMember>();
		/**
		 * @description The field names a query reads for the members. They are worked out the first time they are asked
		 * for, because only a call for records runs a query.
		 */
		private Set<String> queryFieldNames;

		/**
		 * @description Keeps the members of a field set that the running user can read.
		 *
		 * @param foundFieldSet The field set whose members to check.
		 */
		private ReadableFieldSet(FieldSet foundFieldSet)
		{
			fieldSet = foundFieldSet;

			for(FieldSetMember member : foundFieldSet.getFields())
			{
				if(isMemberReadable(member))
				{
					members.add(member);
				}
			}
		}

		/**
		 * @description Gives the field names a query reads for the members: the path of each member and, for each lookup
		 * member whose related name the user can read, the path to the related record's name, such as `Owner.Name`.
		 *
		 * The name path is left out when the user cannot read the name, because a query that checks the user's access
		 * fails on a field the user cannot read. It is checked with UTIL_SObjectDescribe.isFieldPathReadable from the
		 * field set's object, because the query reads it from there.
		 *
		 * The user needs read on the lookup, on each object it points to, and on the Name field there. For a lookup read
		 * through the shared Name record, such as What on a task, that is the Name field of the Name record.
		 *
		 * @return The field names to query.
		 */
		private Set<String> getQueryFieldNames()
		{
			if(queryFieldNames == null)
			{
				queryFieldNames = new Set<String>();

				for(FieldSetMember member : members)
				{
					queryFieldNames.add(member.fieldPath);
					String namePath = UTIL_SObjectDescribe.isLookupFieldType(member.type) ? getLookupNamePath(member) : null;

					if(namePath != null && UTIL_SObjectDescribe.isFieldPathReadable(fieldSet.getSObjectType(), namePath))
					{
						queryFieldNames.add(namePath);
					}
				}
			}

			return queryFieldNames;
		}

		/**
		 * @description Gives the value to show for a member of a record the query returned. For a lookup it is the name
		 * of the related record, for a picklist the label of the value, and for any other field the value as text.
		 *
		 * The name of a related record is read only when the query read it (see getQueryFieldNames). When the user
		 * cannot read that name, the query did not read it, and reading it would fail, so the value to show is empty.
		 *
		 * @param member The member.
		 * @param foundObject The record the query returned, or null when no record was read.
		 * @param fieldValue The value of the member on the record.
		 *
		 * @return The value to show, or null when the member has no value.
		 */
		private Object getDisplayValue(FieldSetMember member, SObject foundObject, Object fieldValue)
		{
			Object displayValue;

			if(fieldValue != null)
			{
				switch on member.type
				{
					when REFERENCE
					{
						String namePath = getLookupNamePath(member);
						displayValue = getQueryFieldNames().contains(namePath) ? UTIL_SObject.getFieldValue(foundObject, namePath) : null;
					}
					when PICKLIST
					{
						Map<String, String> picklistMap = UTIL_SObjectDescribe.getPicklistEntriesMap(member.SObjectField, false);
						displayValue = picklistMap.get(String.valueOf(fieldValue));
					}
					when else
					{
						displayValue = String.valueOf(fieldValue);
					}
				}
			}

			return displayValue;
		}

		/**
		 * @description Checks whether the running user can read one member, along its whole path, the way a query that
		 * checks the user's access checks it.
		 *
		 * The platform's own field token of the member is always checked. For a member with one part, it is a field of the
		 * field set's own object. For a member with a longer path, such as `Lookup__r.Email__c`, it is the last field of
		 * the path.
		 *
		 * A longer path is also checked by UTIL_SObjectDescribe.isFieldPathReadable: every lookup, every object and the
		 * last field on the path must be readable.
		 *
		 * @param member The field set member to check.
		 *
		 * @return True when the running user can read the member.
		 */
		private Boolean isMemberReadable(FieldSetMember member)
		{
			String fieldPath = member.getFieldPath();
			Boolean isLastFieldReadable = UTIL_SObjectDescribe.isFieldAccessible(member.getSObjectField());
			return isLastFieldReadable && (!fieldPath.contains(UTIL_String.DOT) || UTIL_SObjectDescribe.isFieldPathReadable(fieldSet.getSObjectType(), fieldPath));
		}
	}

	/**
	 * @description This wrapper class is used to store the field information
	 */
	public class DTO_FieldSetMember
	{
		/**
		 * @description stores the Label for the fields in the fieldSet
		 */
		@AuraEnabled
		public String fieldLabel {get; set;}
		/**
		 * @description stores the APIName for the fields in the fieldSet
		 */
		@AuraEnabled
		public String fieldAPIName {get; set;}
		/**
		 * @description The display value for the field, will be set when the field is storing the Id of a related object
		 */
		@AuraEnabled
		public Object fieldDisplayValue {get; set;}
		/**
		 * @description stores the value for the field in the fieldSet from the relevant SObject
		 */
		@AuraEnabled
		public Object fieldValue {get; set;}
		/**
		 * @description stores the APIName of the fieldSet
		 */
		@AuraEnabled
		public String fieldSetAPIName {get; set;}
		/**
		 * @description stores the Type of the field in the fieldset
		 */
		@AuraEnabled
		public String fieldType {get; set;}
		/**
		 * @description stores the Label of the fieldSet
		 */
		@AuraEnabled
		public String fieldSetName {get; set;}
		/**
		 * @description Required marker for the field
		 */
		@AuraEnabled
		public Boolean isRequired {get; set;}
		/**
		 * @description Object api name
		 */
		@AuraEnabled
		public String objectName {get; set;}
	}

	/**
	 * @description Contains the relevant object and field api name for FieldSetGroup__mdt
	 *
	 * @see FieldSetGroup__mdt
	 */
	public class DTO_FieldSetGroupApiNames
	{
		/**
		 * @description Contains the API name of the field
		 */
		@AuraEnabled
		public String fieldApiName {get; set;}
		/**
		 * @description Contains the API name of the object
		 */
		@AuraEnabled
		public String objectApiName {get; set;}
	}
}