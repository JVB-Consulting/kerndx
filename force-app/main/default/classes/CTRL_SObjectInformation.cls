// SPDX-License-Identifier: Apache-2.0
/**
 * @description Aura-enabled controller that exposes SObject metadata (fields, record types)
 * for dynamic form rendering in Lightning components.
 *
 * @see CTRL_SObjectInformation_TEST
 *
 * @author Jason van Beukering
 *
 * @group Controllers
 *
 * @date February 2026, December 2026
 */
public inherited sharing class CTRL_SObjectInformation
{
	/**
	 * @description Retrieves field metadata for every field on the given SObject that the running user can read. A
	 * field the user cannot read is left out. When the user cannot read the object at all, the map is empty.
	 *
	 * A name that finds no object gets the same empty map, so the answer does not tell a hidden object from one that
	 * does not exist. A blank name gives a null pointer error.
	 *
	 * @param objectName The SObject API name (e.g., 'Account').
	 *
	 * @return Map keyed by field API name to its metadata wrapper.
	 */
	@AuraEnabled(cacheable=true)
	public static Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> getSObjectAllFieldsInformation(String objectName)
	{
		if(String.isBlank(objectName))
		{
			return UTIL_SObjectDescribe.getAllFieldInformation(objectName);
		}

		if(isObjectUnreadable(objectName))
		{
			return new Map<String, UTIL_SObjectDescribe.DTO_FieldInformation>();
		}

		return UTIL_SObjectDescribe.getAllReadableFieldInformation(objectName);
	}

	/**
	 * @description Retrieves field metadata for a specific list of fields on the given SObject. A field the running
	 * user cannot read is left out. When the user cannot read the object at all, the map is empty.
	 *
	 * A name that finds no object gets the same empty map, so the answer does not tell a hidden object from one that
	 * does not exist.
	 *
	 * @param objectName The SObject API name.
	 * @param fieldList List of field API names to inspect.
	 *
	 * @return Map keyed by field API name to its metadata wrapper, or null when objectName is blank.
	 */
	@AuraEnabled(cacheable=true)
	public static Map<String, UTIL_SObjectDescribe.DTO_FieldInformation> getSObjectFieldInformation(String objectName, List<String> fieldList)
	{
		if(String.isBlank(objectName))
		{
			return UTIL_SObjectDescribe.getFieldInformation(objectName, fieldList);
		}

		if(isObjectUnreadable(objectName))
		{
			return new Map<String, UTIL_SObjectDescribe.DTO_FieldInformation>();
		}

		return UTIL_SObjectDescribe.getReadableFieldInformation(objectName, fieldList);
	}

	/**
	 * @description Checks whether the answer for an object name must be empty. That is so when the name is not blank and
	 * it finds no object, or finds an object the running user cannot read. A blank name is not checked here: each
	 * caller keeps its own answer for it.
	 *
	 * @param objectName The SObject API name, as the caller gave it.
	 *
	 * @return True when the answer must be empty. False for a blank name.
	 */
	private static Boolean isObjectUnreadable(String objectName)
	{
		return String.isNotBlank(objectName) && !UTIL_SObjectDescribe.isObjectAccessible(UTIL_SObjectDescribe.getSObjectTypeByName(objectName));
	}

	/**
	 * @description Retrieves all record types defined on the given SObject. When the running user cannot read the
	 * object, or the name finds no object, the list is empty.
	 *
	 * @param objectName The SObject API name.
	 *
	 * @return List of record type metadata wrappers.
	 */
	@AuraEnabled(cacheable=true)
	public static List<DTO_RecordTypeInformation> getRecordTypes(String objectName)
	{
		List<DTO_RecordTypeInformation> items = new List<DTO_RecordTypeInformation>();

		if(isObjectUnreadable(objectName))
		{
			return items;
		}

		for(RecordTypeInfo info : UTIL_SObjectDescribe.getDescribe(objectName).getDescribe().recordTypeInfos)
		{
			DTO_RecordTypeInformation item = new DTO_RecordTypeInformation();
			item.name = info.developerName;
			item.label = info.name;
			item.available = info.isAvailable();
			item.active = info.isActive();
			item.master = info.isMaster();
			item.recordTypeId = info.recordTypeId;
			items.add(item);
		}

		return items;
	}

	/**
	 * @description Wrapper for a single record type's metadata.
	 */
	public class DTO_RecordTypeInformation
	{
		/**
		 * @description The developer (API) name of the record type.
		 */
		@AuraEnabled
		public String name;
		/**
		 * @description The UI label of the record type.
		 */
		@AuraEnabled
		public String label;
		/**
		 * @description Whether the record type is available to the running user.
		 */
		@AuraEnabled
		public Boolean available;
		/**
		 * @description Whether the record type is currently active.
		 */
		@AuraEnabled
		public Boolean active;
		/**
		 * @description Whether this is the master (default) record type.
		 */
		@AuraEnabled
		public Boolean master;
		/**
		 * @description The 18-character record type ID.
		 */
		@AuraEnabled
		public Id recordTypeId;
	}
}