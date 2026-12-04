// SPDX-License-Identifier: Apache-2.0
/**
 * @description Internal logic handler for the `FLOW_SendEmail` Invocable Method.
 * Orchestrates the email sending process including:
 * 1. Validation of inputs and Organization Email Deliverability.
 * 2. Construction of the email body (rendering templates + custom merge fields).
 * 3. Invocation of a decoupling Flow to handle the actual send.
 * 4. Logging of Tasks (Activities) if configured.
 *
 * Who sends the email is told in the description of `FLOW_SendEmail` and of its field
 * `FLOW_SendEmail.DTO_Request.orgWideEmailAddress`.
 *
 * @see FLOW_SendEmail
 * @see FLOW_SendEmail_TEST
 * @see FLOW_SendEmailSender_TEST
 *
 * @author Jason van Beukering
 *
 * @group Email
 *
 * @date November 2025, November 2026
 */
@SuppressWarnings('PMD.CognitiveComplexity,PMD.CyclomaticComplexity')
public inherited sharing class FLOW_SendEmailInternal
{
	/**
	 * @description Test-only flag to simulate a DML exception during Task creation.
	 */
	@TestVisible
	private static Boolean simulateFailedActivityLogging = false;

	/**
	 * @description Test-only flag to simulate an exception during Flow Invocation.
	 */
	@TestVisible
	private static Boolean simulateFailedFlowExecution = false;

	/**
	 * @description Test-only flag to simulate restricted email deliverability.
	 * Required to cover the error handling block that is normally bypassed in tests.
	 */
	@TestVisible
	private static Boolean simulateRestrictedDeliverability = false;

	/**
	 * @description The SObject API name of a User recipient, the one person object the platform will not log
	 * an email against. Declared before the sets that read it: a static initialiser cannot reference a static
	 * declared below it.
	 */
	private static final String USER_OBJECT_NAME = 'User';

	/**
	 * @description Set of SObject API Names that qualify as "Who" objects (Human recipients).
	 * Used to correctly assign `TargetObjectId` vs `WhatId`.
	 */
	@TestVisible
	private static final Set<String> PERSON_OBJECT_NAMES = new Set<String>
	{
			'Contact',
			'Lead',
			USER_OBJECT_NAME
	};

	/**
	 * @description The SObject API names a Task accepts as its `WhoId`. A User is a valid email recipient but
	 * never a Task `WhoId`, so an activity logged for an email to a User carries the related record only.
	 */
	private static final Set<String> TASK_WHO_OBJECT_NAMES = new Set<String>
	{
			'Contact',
			'Lead'
	};

	/**
	 * @description The API Name of the Autolaunched Flow used to physically send the email.
	 * This decoupling allows for complex administration (e.g., pausing, rerouting) without code changes.
	 */
	private static final String FLOW_EMAIL_SENDER_API_NAME = 'SendEmailService';

	/**
	 * @description The output variable of the SendEmailService flow that holds the reason Salesforce gave when the
	 * flow's email action could not send, for example because the running user may not use the org-wide address.
	 * The flow leaves it empty when the email was sent.
	 */
	private static final String FLOW_FAULT_MESSAGE_VARIABLE_NAME = 'varFaultMessage';

	/**
	 * @description The output variable of the SendEmailService flow that is true when the flow's email action could not
	 * send. Kern decides from this variable, not from the reason, because Salesforce sometimes gives no reason.
	 */
	private static final String FLOW_FAILED_VARIABLE_NAME = 'varFailed';

	/**
	 * @description The text Salesforce gives as the reason when it has no reason to give, for example when the running
	 * user may not save the email as an activity on the related record. Kern treats it the same as an empty reason.
	 */
	private static final String SALESFORCE_TEXT_FOR_NO_REASON = 'null';

	/**
	 * @description The first closed Task status value in the org. Lazily queried once per transaction
	 * to support orgs with customised Task status picklists.
	 */
	private static final String closedTaskStatus
	{
		get
		{
			if(closedTaskStatus == null)
			{
				TaskStatus status = (TaskStatus)QRY_Builder.selectFrom(TaskStatus.SObjectType)
						.systemModeInternal()
						.addField(TaskStatus.MasterLabel)
						.condition(TaskStatus.IsClosed).equals(true)
						.getFirst();

				closedTaskStatus = status?.MasterLabel ?? 'Completed';
			}

			return closedTaskStatus;
		}
		set;
	}

	/**
	 * @description Main entry point for processing a batch of email requests.
	 * Iterates through requests, performs validation, constructs emails, and invokes the sender Flow.
	 *
	 * @param emailRequests List of request DTOs passed from the `FLOW_SendEmail` class.
	 *
	 * @return List of response DTOs mapping 1-to-1 with the input requests.
	 */
	public static List<FLOW_SendEmail.DTO_Response> processEmailRequests(List<FLOW_SendEmail.DTO_Request> emailRequests)
	{
		Set<String> orgWideEmailAddresses = new Set<String>();
		Set<String> templateUniqueNames = new Set<String>();
		Set<Id> recipientIds = new Set<Id>();

		// Bulkify: Collect all required external references
		for(FLOW_SendEmail.DTO_Request emailRequest : emailRequests)
		{
			if(String.isNotBlank(emailRequest.orgWideEmailAddress))
			{
				orgWideEmailAddresses.add(emailRequest.orgWideEmailAddress.trim());
			}
			if(String.isNotBlank(emailRequest.templateUniqueName))
			{
				templateUniqueNames.add(emailRequest.templateUniqueName);
			}
			Id toId = UTIL_SObject.validateId(emailRequest.toAddress);
			if(toId != null)
			{
				recipientIds.add(toId);
			}
		}

		// Query configuration data
		List<OrgWideEmailAddress> orgWideAddresses = new SEL_OrgWideEmailAddress().findByName(orgWideEmailAddresses);
		Map<String, OrgWideEmailAddress> orgWideAddressByLowerCase = indexOrgWideAddressByLowerCase(orgWideAddresses);

		List<EmailTemplate> emailTemplates = new SEL_EmailTemplate().findByName(templateUniqueNames);
		Map<String, SObject> templateMap = UTIL_SObject.indexByStringKey(emailTemplates, EmailTemplate.DeveloperName);

		//Map IDs to Email Addresses (Used when standard logging is False)
		Map<Id, String> recipientEmailMap = getRecipientEmails(recipientIds);

		List<FLOW_SendEmail.DTO_Response> dtoResponses = new List<FLOW_SendEmail.DTO_Response>();
		Map<Integer, Task> requestIndexToFlowTask = new Map<Integer, Task>();
		Set<String> loggedFaultMessages = new Set<String>();

		// Process each request
		for(Integer requestIndex = 0; requestIndex < emailRequests.size(); requestIndex++)
		{
			FLOW_SendEmail.DTO_Request dtoRequest = emailRequests[requestIndex];
			FLOW_SendEmail.DTO_Response dtoResponse = new FLOW_SendEmail.DTO_Response();
			dtoResponse.success = true;

			// Compute recipient identity once per request
			Id recipientId = UTIL_SObject.validateId(dtoRequest.toAddress);
			String recipientObjectName = recipientId != null ? UTIL_SObjectDescribe.getObjectNameFromId(recipientId) : null;

			OrgWideEmailAddress senderAddress = orgWideAddressByLowerCase.get(dtoRequest.orgWideEmailAddress?.trim().toLowerCase());
			String senderRefusal = getSenderRefusal(dtoRequest.orgWideEmailAddress, senderAddress);
			String validationErrorMessage = validateRequest(dtoRequest, templateMap, recipientId, recipientObjectName, senderRefusal);
			if(String.isNotBlank(validationErrorMessage))
			{
				dtoResponse.success = false;
				dtoResponse.errors = validationErrorMessage;
				dtoResponses.add(dtoResponse);
				continue;
			}

			Messaging.SingleEmailMessage mergedEmail;
			try
			{
				mergedEmail = constructEmail(dtoRequest, templateMap, recipientId, recipientObjectName);
			}
			catch(Exception error)
			{
				dtoResponse.success = false;
				dtoResponse.errors = 'Email Construction Failed: ' + error.getMessage();
				dtoResponses.add(dtoResponse);
				LOG_Builder.build().error(dtoResponse.errors).at(FLOW_SendEmailInternal.class.getName() + '/processEmailRequests').emit();
				continue;
			}

			String flowToAddress = resolveFlowRecipient(dtoRequest, recipientId, recipientEmailMap);

			Map<String, Object> flowVariables = buildFlowVariables
					(
							dtoRequest,
							mergedEmail,
							senderAddress?.Address ?? UTIL_String.EMPTY,
							flowToAddress
					);
			String flowErrorMessage = invokeFlow
					(
							simulateFailedFlowExecution ? 'INVALID_FLOW_NAME' : FLOW_EMAIL_SENDER_API_NAME,
							flowVariables,
							loggedFaultMessages
					);

			if(String.isNotBlank(flowErrorMessage))
			{
				dtoResponse.success = false;
				dtoResponse.errors = flowErrorMessage;
			}
			else if(!UTIL_Boolean.isTrue(dtoRequest.useStandardLogActivity) && UTIL_Boolean.isTrue(dtoRequest.saveAsActivity) && String.isNotBlank(dtoRequest.whatId))
			{
				Task task = (Task)TST_Builder.of(Task.SObjectType)
						.withOptionalField(Task.Priority)
						.withOverride(Task.ActivityDate, Date.today())
						.withOverride(Task.Description, 'Email sent via Workflow Engine (' + FLOW_EMAIL_SENDER_API_NAME + ') using Template: ' + dtoRequest.templateUniqueName)
						.withOverride(Task.Status, closedTaskStatus)
						.withOverride(Task.Subject, 'Email Sent: ' + dtoRequest.templateUniqueName)
						.withOverride(Task.WhatId, simulateFailedActivityLogging ? UserInfo.getUserId() : dtoRequest.whatId)
						.withOverride(Task.WhoId, TASK_WHO_OBJECT_NAMES.contains(recipientObjectName) ? dtoRequest.toAddress : null)
						.withoutInsertion()
						.build();

				requestIndexToFlowTask.put(requestIndex, task);
			}

			dtoResponses.add(dtoResponse);
		}

		// Activity Logging (Batch DML)
		handleActivityLogging(requestIndexToFlowTask, dtoResponses);

		return dtoResponses;
	}

	/**
	 * @description Resolves what the Flow receives as the recipient. The Flow's by-Id action only works when it
	 * logs the email as an activity: it ignores an Id otherwise (the "0 recipients" error). So the Id reaches the
	 * Flow only when standard logging AND an activity are both wanted; every other case sends by address, falling
	 * back to the original value when no address could be found (e.g. a Contact without an email), so the Flow or
	 * the platform raises the natural error rather than receiving null.
	 *
	 * Marked `@TestVisible` so `FLOW_SendEmail_TEST` can call it. The platform checks the recipient only when the email is delivered, and a
	 * test never delivers an email. So, short of a real send, calling this method is the only way to test the rule.
	 *
	 * @param request The email request DTO.
	 * @param recipientId The resolved recipient ID, or null if the toAddress is an email string.
	 * @param recipientEmailByIdMap Email addresses by recipient Id, for the by-address route.
	 *
	 * @return The recipient the Flow receives: the record Id, or an email address.
	 */
	@TestVisible
	private static String resolveFlowRecipient(FLOW_SendEmail.DTO_Request request, Id recipientId, Map<Id, String> recipientEmailByIdMap)
	{
		if(usesStandardActivityLogging(request))
		{
			return request.toAddress;
		}

		return recipientEmailByIdMap.get(recipientId) ?? request.toAddress;
	}

	/**
	 * @description Indexes the org's org-wide addresses by their address in lower case, without surrounding spaces, so
	 * a caller's address is found whatever its letter case.
	 *
	 * @param orgWideAddresses The org-wide addresses read for the call.
	 *
	 * @return Each org-wide address, by its address in lower case.
	 */
	private static Map<String, OrgWideEmailAddress> indexOrgWideAddressByLowerCase(List<OrgWideEmailAddress> orgWideAddresses)
	{
		Map<String, OrgWideEmailAddress> orgWideAddressByLowerCase = new Map<String, OrgWideEmailAddress>();
		for(OrgWideEmailAddress orgWideAddress : orgWideAddresses)
		{
			orgWideAddressByLowerCase.put(orgWideAddress.Address.trim().toLowerCase(), orgWideAddress);
		}
		return orgWideAddressByLowerCase;
	}

	/**
	 * @description Works out why Kern refuses to send from the sender a request asks for. An empty address asks for the
	 * running user, and is never refused. A named address must be one of the org's org-wide addresses, and verified.
	 * A named address never falls back to the running user: Kern sends from the org's address, or refuses the request.
	 *
	 * @param requestedAddress The sender address of the request, as the caller passed it.
	 * @param orgWideAddress The org-wide address found for the requested address, or null when none was found.
	 *
	 * @return The refusal message, or `null` when the request may send from that sender.
	 */
	private static String getSenderRefusal(String requestedAddress, OrgWideEmailAddress orgWideAddress)
	{
		if(String.isBlank(requestedAddress))
		{
			return null;
		}

		List<String> formatArguments = new List<String> {requestedAddress.trim()};
		if(orgWideAddress == null)
		{
			return String.format(System.Label.SendEmail_OrgWideAddressNotFound, formatArguments);
		}
		if(!orgWideAddress.IsVerified)
		{
			return String.format(System.Label.SendEmail_OrgWideAddressNotVerified, formatArguments);
		}
		return null;
	}

	/**
	 * @description Retrieves email addresses for a set of Contact, Lead, or User IDs.
	 * This is required to support the "Standard Logging = False" flow path, which requires a raw email string.
	 *
	 * @param recipientIds Set of IDs to resolve.
	 *
	 * @return Map of RecordId to Email Address.
	 */
	private static Map<Id, String> getRecipientEmails(Set<Id> recipientIds)
	{
		Map<String, Set<Id>> objectNameToIdMap = new Map<String, Set<Id>>();

		for(Id recipientId : recipientIds)
		{
			String objectName = UTIL_SObjectDescribe.getObjectNameFromId(recipientId);

			if(PERSON_OBJECT_NAMES.contains(objectName))
			{
				Set<Id> objectIds = objectNameToIdMap.get(objectName);

				if(objectIds == null)
				{
					objectIds = new Set<Id>();
					objectNameToIdMap.put(objectName, objectIds);
				}

				objectIds.add(recipientId);
			}
		}

		Map<Id, String> recipientEmailByIdMap = new Map<Id, String>();
		final String emailField = 'Email';

		for(String objectName : objectNameToIdMap.keySet())
		{
			Set<Id> objectIds = objectNameToIdMap.get(objectName);

			for(SObject foundObject : QRY_Builder.selectFrom(UTIL_SObjectDescribe.getSObjectTypeByName(objectName))
					.systemModeInternal()
					.fields(new List<String> {emailField})
					.condition('Id').isIn(new List<Id>(objectIds))
					.toList())
			{
				recipientEmailByIdMap.put(foundObject.Id, String.valueOf(foundObject.get(emailField)));
			}
		}

		return recipientEmailByIdMap;
	}

	/**
	 * @description Handles the bulk insertion of Task records for successful emails.
	 * Updates the corresponding `DTO_Response` if the Task insertion fails. Empties the transaction's in-memory query
	 * cache before the insert.
	 *
	 * @param requestIndexToFlowTask Map of Request Index to the Task object to insert.
	 * @param dtoResponses The list of response objects to update in case of DML errors.
	 */
	private static void handleActivityLogging(Map<Integer, Task> requestIndexToFlowTask, List<FLOW_SendEmail.DTO_Response> dtoResponses)
	{
		List<Task> tasksToInsert = requestIndexToFlowTask.values();
		if(!tasksToInsert.isEmpty())
		{
			// The Task insert is a write outside DML_Transaction, so a cached read of Task must not outlive it.
			QRY_Engine.clearQueryResultMemoryCache();
			List<Database.SaveResult> dmlResults = Database.insert(tasksToInsert, false, AccessLevel.SYSTEM_MODE);

			Integer taskIndex = 0;
			for(Integer requestIndex : requestIndexToFlowTask.keySet())
			{
				Database.SaveResult saveResult = dmlResults[taskIndex];
				taskIndex++;

				FLOW_SendEmail.DTO_Response response = dtoResponses[requestIndex];

				if(!saveResult.isSuccess())
				{
					response.success = false;
					response.errors = (response.errors != null ? response.errors + UTIL_String.LF : UTIL_String.EMPTY) +
							'Activity Logging Failed: ' +
							LOG_Engine.extractErrorMessage(saveResult.errors);

					LOG_Builder.build()
							.error('Activity insertion failed for request index ' + requestIndex + UTIL_String.COLON + response.errors)
							.at(FLOW_SendEmailInternal.class.getName() + '/handleActivityLogging')
							.emit();
				}
			}
		}
	}

	/**
	 * @description Validates the request against environment capabilities and configuration.
	 *
	 * **Robustness Note:** This method checks `UTIL_Email.getEmailDeliverabilityAccessLevel()`.
	 * If the Org has email disabled (`NO_ACCESS`), this method will fail gracefully.
	 * However, if `Test.isRunningTest()` is true, it *bypasses* the failure to allow unit tests
	 * to cover the downstream logic (Flow invocation, email construction) even in restricted Sandboxes.
	 *
	 * @param request The email request DTO.
	 * @param templateMap Map of available EmailTemplate SObjects.
	 * @param recipientId The resolved recipient ID, or null if the toAddress is an email string.
	 * @param recipientObjectName The SObject API name of the recipient ID, or null.
	 * @param senderRefusal Why the request may not send from the sender it asks for (see getSenderRefusal), or null.
	 *
	 * @return Error message string if validation fails; `null` if successful.
	 */
	@SuppressWarnings('PMD.ExcessiveParameterList')
	private static String validateRequest
			(
					FLOW_SendEmail.DTO_Request request,
					Map<String, SObject> templateMap,
					Id recipientId,
					String recipientObjectName,
					String senderRefusal
			)
	{
		List<String> messages = new List<String>();

		UTIL_Email.DeliverabilityAccessLevel accessLevel = UTIL_Email.getEmailDeliverabilityAccessLevel();

		if((accessLevel != UTIL_Email.DeliverabilityAccessLevel.ALL_EMAIL && !Test.isRunningTest()) || simulateRestrictedDeliverability)
		{
			messages.add('Email Deliverability is disabled or restricted (Level: ' + accessLevel.name() + '). Cannot send.');
		}

		if(!templateMap.containsKey(request.templateUniqueName))
		{
			messages.add('Email Template not found: ' + request.templateUniqueName);
		}

		if(recipientId != null && !PERSON_OBJECT_NAMES.contains(recipientObjectName))
		{
			messages.add('Invalid To Address ID (' + recipientObjectName + '). Must be a Contact, Lead, User Id or a valid Email Address.');
		}

		if(recipientObjectName == USER_OBJECT_NAME && usesStandardActivityLogging(request))
		{
			messages.add('Standard activity logging cannot target a User: Salesforce does not log an email sent to a User. '
					+ 'Send to the email address, turn off Save as Activity, or use custom activity logging.');
		}

		if(String.isNotBlank(senderRefusal))
		{
			messages.add(senderRefusal);
		}

		return UTIL_String.join(messages, UTIL_String.COMMA);
	}

	/**
	 * @description Whether the request logs the email through the platform's own activity logging: standard
	 * logging chosen AND an activity wanted. Only then does the Flow's by-Id action have a purpose.
	 *
	 * @param request The email request DTO.
	 *
	 * @return `true` when the platform is to log the email as an activity.
	 */
	private static Boolean usesStandardActivityLogging(FLOW_SendEmail.DTO_Request request)
	{
		return UTIL_Boolean.isTrue(request.useStandardLogActivity) && UTIL_Boolean.isTrue(request.saveAsActivity);
	}

	/**
	 * @description Builds the input variables of the `SendEmailService` Flow for one request.
	 *
	 * @param request The email request DTO.
	 * @param mergedEmail The constructed `SingleEmailMessage` with merged content.
	 * @param senderAddress The org's own spelling of the org-wide address to send from, or an empty text to send from the running user.
	 * @param targetAddress The resolved address to send to. If Standard Logging is OFF, this will be an Email Address string.
	 *
	 * @return The flow's input variables, by name.
	 */
	@SuppressWarnings('PMD.ExcessiveParameterList')
	private static Map<String, Object> buildFlowVariables
			(
					FLOW_SendEmail.DTO_Request request,
					Messaging.SingleEmailMessage mergedEmail,
					String senderAddress,
					String targetAddress
			)
	{
		Map<String, Object> flowVariables = new Map<String, Object>();

		flowVariables.put('varFileIds', request.fileIds ?? new List<Id>());
		flowVariables.put('varHtmlBody', mergedEmail.getHtmlBody() ?? UTIL_String.EMPTY);
		flowVariables.put('varOrgWideEmailAddress', senderAddress);
		flowVariables.put('varRelatedId', request.whatId);
		flowVariables.put('varSaveAsActivity', usesStandardActivityLogging(request));
		flowVariables.put('varSubject', mergedEmail.getSubject());
		flowVariables.put('varTextBody', mergedEmail.getPlainTextBody() ?? UTIL_String.EMPTY);
		flowVariables.put('varToAddress', targetAddress ?? UTIL_String.EMPTY);

		return flowVariables;
	}

	/**
	 * @description Invokes the `SendEmailService` Flow to handle the actual email delivery.
	 *
	 * The flow runs as the running user, so Salesforce decides whether that user may send from the org-wide address.
	 * When Salesforce's email action cannot send, the flow marks the send as failed, keeps Salesforce's message in an
	 * output variable and ends normally. This method then gives that message back, so the request fails with
	 * Salesforce's own words.
	 *
	 * Salesforce sometimes gives no message, or only the text "null". The request then fails with a message of Kern's
	 * own. Each different message is logged once for each call, however many requests fail with it.
	 *
	 * @param flowApiName The API name of the Flow.
	 * @param flowVariables The flow's input variables, by name (see buildFlowVariables).
	 * @param loggedFaultMessages The messages already logged in this call. A message not in the set is logged and added.
	 *
	 * @return The message when the email action could not send, an error message when the Flow throws an exception, or
	 * `null` when the email was sent.
	 */
	private static String invokeFlow(String flowApiName, Map<String, Object> flowVariables, Set<String> loggedFaultMessages)
	{
		try
		{
			String prefixedFlowName = UTIL_System.getManagedPackageNamespace() + UTIL_String.DOUBLE_UNDERSCORE + flowApiName;
			Flow.Interview flowInterview = UTIL_System.createInterview(prefixedFlowName, flowVariables);
			flowInterview.start();

			if(!UTIL_Boolean.isTrue((Boolean)flowInterview.getVariableValue(FLOW_FAILED_VARIABLE_NAME)))
			{
				return null;
			}

			String faultMessage = ((String)flowInterview.getVariableValue(FLOW_FAULT_MESSAGE_VARIABLE_NAME))?.trim();
			if(String.isBlank(faultMessage) || faultMessage == SALESFORCE_TEXT_FOR_NO_REASON)
			{
				faultMessage = System.Label.SendEmail_FlowFailedWithoutMessage;
			}
			if(loggedFaultMessages.add(faultMessage))
			{
				LOG_Builder.build().error('Flow ' + flowApiName + ' could not send: ' + faultMessage).at(FLOW_SendEmailInternal.class.getName() + '/invokeFlow').emit();
			}
			return faultMessage;
		}
		catch(Exception error)
		{
			LOG_Builder.build().error('Flow ' + flowApiName + ' failed: ' + error.getMessage()).at(FLOW_SendEmailInternal.class.getName() + '/invokeFlow').emit();
			return 'Flow Invocation Failed: ' + error.getMessage();
		}
	}

	/**
	 * @description Constructs the `Messaging.SingleEmailMessage` object.
	 * Renders the stored Salesforce Email Template and applies custom `[key]` replacements.
	 *
	 * @param emailRequest The email request DTO.
	 * @param templateMap Map of EmailTemplate SObjects.
	 * @param recipientId The resolved recipient ID, or null if the toAddress is an email string.
	 * @param recipientObjectName The SObject API name of the recipient ID, or null.
	 *
	 * @return A fully constructed and merged email message object.
	 */
	@SuppressWarnings('PMD.ValidateCrudFlsEmailMessageWhoIdWhatId')
	private static Messaging.SingleEmailMessage constructEmail
			(
					FLOW_SendEmail.DTO_Request emailRequest,
					Map<String, SObject> templateMap,
					Id recipientId,
					String recipientObjectName
			)
	{
		Id targetObjectId = PERSON_OBJECT_NAMES.contains(recipientObjectName) ? recipientId : null;

		targetObjectId = targetObjectId == null && PERSON_OBJECT_NAMES.contains(UTIL_SObjectDescribe.getObjectNameFromId(emailRequest.whatId)) ?
				emailRequest.whatId : targetObjectId;

		Messaging.SingleEmailMessage emailMessage = Messaging.renderStoredEmailTemplate
				(
						templateMap.get(emailRequest.templateUniqueName)?.Id,
						targetObjectId,
						emailRequest.whatId,
						Messaging.AttachmentRetrievalOption.METADATA_ONLY
				);

		// Apply Custom Merge Fields (overriding standard template rendering)
		emailMessage.setSubject(replaceMergeFields(emailMessage.getSubject(), emailRequest.mergeFields));
		emailMessage.setHtmlBody(replaceMergeFields(emailMessage.getHtmlBody(), emailRequest.mergeFields));
		emailMessage.setPlainTextBody(replaceMergeFields(emailMessage.getPlainTextBody(), emailRequest.mergeFields));

		return emailMessage;
	}

	/**
	 * @description Helper method to replace custom placeholders (format `[key]`) in email content.
	 *
	 * @param emailBody The text content to process.
	 * @param mergeFields List of name-value pairs for replacement.
	 *
	 * @return The processed string with replacements applied.
	 */
	private static String replaceMergeFields(String emailBody, List<DTO_NameValue> mergeFields)
	{
		String replacedBody = emailBody;
		if(mergeFields?.isEmpty() == false && String.isNotBlank(replacedBody))
		{
			for(DTO_NameValue mergeField : mergeFields)
			{
				replacedBody = replacedBody.replace('[' + mergeField.name + ']', mergeField.value ?? UTIL_String.EMPTY);
			}
		}
		return replacedBody;
	}
}