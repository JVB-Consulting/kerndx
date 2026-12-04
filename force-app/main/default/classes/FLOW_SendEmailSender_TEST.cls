// SPDX-License-Identifier: Apache-2.0
/**
 * @description Tests who sends an email through the FLOW_SendEmail Flow action. A request that names a sender address
 * sends from that org-wide address, or is refused when the org does not have the address or has not verified it.
 *
 * A request with no sender address sends from the running user, and is never refused for its sender. The org-wide
 * addresses are mocked, so no test reads the real ones of the org. The tests also check what a request answers, and
 * what Kern logs, when the flow cannot send.
 *
 * Some checks look for words in the error text that Salesforce itself writes. That text is in the language of the
 * user who runs the tests, so these checks expect a test user whose language is English.
 *
 * @see FLOW_SendEmail
 * @see FLOW_SendEmailInternal
 *
 * @author Jason van Beukering
 *
 * @group Email
 *
 * @date November 2026
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest(seeAllData=false isParallel=true)
private class FLOW_SendEmailSender_TEST
{
	/**
	 * @description The start of the error a request gets when the flow that sends the email fails.
	 */
	private static final String FLOW_INVOCATION_FAILED = 'Flow Invocation Failed';

	/**
	 * @description The error Salesforce gives in a test when the flow's email action is asked to send from an org-wide
	 * address the org does not have. The org-wide addresses in these tests are mocked, so the org never has them. This
	 * error shows that the address reached the flow as the sender, in place of the running user.
	 */
	private static final String ORG_WIDE_ADDRESS_NOT_VALID = 'Org-Wide Email provided is not valid';

	/**
	 * @description The name of an email template that the org does not have.
	 */
	private static final String MISSING_TEMPLATE_NAME = 'NoSuchTemplate';

	/**
	 * @description The start of the error a request gets when its email template is not found.
	 */
	private static final String TEMPLATE_NOT_FOUND = 'Email Template not found: ';

	/**
	 * @description Marks the place in a sender refusal where the address goes. The text before it is the same for every
	 * address.
	 */
	private static final String ADDRESS_PLACEHOLDER = '{0}';

	/**
	 * @description The start of a mocked org-wide address that the tests store in lower case.
	 */
	private static final String NO_REPLY_ADDRESS_START = 'noreply.';

	/**
	 * @description The domain of the mocked org-wide addresses.
	 */
	private static final String EXAMPLE_DOMAIN = '@example.com';

	/**
	 * @description The length of the random part of a mocked org-wide address and of a personal template name.
	 */
	private static final Integer RANDOM_PART_LENGTH = 10;

	/**
	 * @description Spaces a caller might leave around an address. Kern removes them before it looks for the address.
	 */
	private static final String SURROUNDING_SPACES = '  ';

	/**
	 * @description A word in the error Salesforce gives when the org's email domain is not verified. With the next
	 * word it lets a running-user send fail in such an org without failing the test.
	 */
	private static final String DOMAIN_WORD = 'domain';

	/**
	 * @description The other word in the error Salesforce gives when the org's email domain is not verified.
	 */
	private static final String VERIFIED_WORD = 'verified';

	/**
	 * @description The number of requests in the test that sends one request with no sender and one with a sender of
	 * only spaces.
	 */
	private static final Integer REQUESTS_WITHOUT_SENDER_COUNT = 2;

	/**
	 * @description The number of requests in the test that decides the sender for each request of one call.
	 */
	private static final Integer MIXED_SENDER_REQUEST_COUNT = 5;

	/**
	 * @description Kern's permission set that lets a user read records of the test object Foobar__c, but only the ones
	 * shared with that user.
	 */
	private static final String READ_ONLY_PERMISSION_SET_NAME = 'ReadOnly';

	/**
	 * @description The company name of the user who may read Foobar__c records but cannot see the one the email is about.
	 */
	private static final String USER_WITHOUT_RECORD_ACCESS_COMPANY = 'FLOW_SendEmailSender_TEST no record access';

	/**
	 * @description The start of the name of an email template a test user makes in its personal folder.
	 */
	private static final String PERSONAL_TEMPLATE_NAME_START = 'SendEmailSenderTest';

	/**
	 * @description The type of an email template whose body is plain text.
	 */
	private static final String TEXT_TEMPLATE_TYPE = 'text';

	/**
	 * @description Where Kern logs that the flow could not send an email.
	 */
	private static final String INVOKE_FLOW_LOG_LOCATION = FLOW_SendEmailInternal.class.getName() + '/invokeFlow';

	/**
	 * @description Two requests in one call send to an email address: one names no sender, the other names a sender of
	 * only spaces. Both count as naming no sender, so both emails go from the running user, and neither is refused.
	 */
	@IsTest
	private static void shouldSendFromTheRunningUserWhenTheSenderIsEmptyOrOnlySpaces()
	{
		Foobar__c newFoobar = TST_Factory.insertFoobar();
		FLOW_SendEmail.DTO_Request requestWithoutSender = newRequest(null, newFoobar.Id);
		FLOW_SendEmail.DTO_Request requestWithSpacesOnly = newRequest(SURROUNDING_SPACES, newFoobar.Id);

		List<FLOW_SendEmail.DTO_Response> dtoResponses = sendEmails(new List<FLOW_SendEmail.DTO_Request> {requestWithoutSender, requestWithSpacesOnly});

		Assert.areEqual(REQUESTS_WITHOUT_SENDER_COUNT, dtoResponses.size(), 'Expected one response for each request, got ' + dtoResponses);
		for(FLOW_SendEmail.DTO_Response response : dtoResponses)
		{
			assertSentFromTheRunningUser(response);
		}
	}

	/**
	 * @description A request names a sender that is not one of the org's org-wide addresses, with spaces around it.
	 * The request is refused with a message that names the address without the spaces, and the flow is never reached.
	 * A named sender never falls back to the running user.
	 */
	@IsTest
	private static void shouldRefuseAnAddressTheOrgDoesNotHave()
	{
		Foobar__c newFoobar = TST_Factory.insertFoobar();
		String unknownAddress = UTIL_Random.randomEmail();
		TST_Mock.registerNext(OrgWideEmailAddress.SObjectType, new List<SObject>());
		FLOW_SendEmailInternal.simulateFailedFlowExecution = true;

		List<FLOW_SendEmail.DTO_Response> dtoResponses = sendEmails
				(
						new List<FLOW_SendEmail.DTO_Request> {newRequest(SURROUNDING_SPACES + unknownAddress + SURROUNDING_SPACES, newFoobar.Id)}
				);

		assertRefused(dtoResponses.iterator().next(), String.format(System.Label.SendEmail_OrgWideAddressNotFound, new List<String> {unknownAddress}));
	}

	/**
	 * @description A request names an org-wide address that the org has but has not verified. Salesforce cannot send
	 * from it, so the request is refused with a message that names the address, and the flow is never reached.
	 */
	@IsTest
	private static void shouldRefuseAnOrgWideAddressThatIsNotVerified()
	{
		Foobar__c newFoobar = TST_Factory.insertFoobar();
		String unverifiedAddress = newNoReplyAddress();
		registerOrgWideAddress(unverifiedAddress, false);
		FLOW_SendEmailInternal.simulateFailedFlowExecution = true;

		List<FLOW_SendEmail.DTO_Response> dtoResponses = sendEmails(new List<FLOW_SendEmail.DTO_Request> {newRequest(unverifiedAddress, newFoobar.Id)});

		assertRefused(dtoResponses.iterator().next(), String.format(System.Label.SendEmail_OrgWideAddressNotVerified, new List<String> {unverifiedAddress}));
	}

	/**
	 * @description A request names an address the org does not have, and an email template the org does not have. The
	 * errors hold both problems: a sender refusal does not hide the other error.
	 */
	@IsTest
	private static void shouldKeepTheOtherErrorsBesideASenderRefusal()
	{
		Foobar__c newFoobar = TST_Factory.insertFoobar();
		String unknownAddress = UTIL_Random.randomEmail();
		TST_Mock.registerNext(OrgWideEmailAddress.SObjectType, new List<SObject>());
		FLOW_SendEmailInternal.simulateFailedFlowExecution = true;
		FLOW_SendEmail.DTO_Request request = newRequest(unknownAddress, newFoobar.Id);
		request.templateUniqueName = MISSING_TEMPLATE_NAME;

		List<FLOW_SendEmail.DTO_Response> dtoResponses = sendEmails(new List<FLOW_SendEmail.DTO_Request> {request});

		FLOW_SendEmail.DTO_Response response = dtoResponses.iterator().next();
		assertRefused(response, String.format(System.Label.SendEmail_OrgWideAddressNotFound, new List<String> {unknownAddress}));
		Assert.isTrue(response.errors.contains(TEMPLATE_NOT_FOUND + MISSING_TEMPLATE_NAME), 'Expected the errors to keep the missing template, got ' + response.errors);
	}

	/**
	 * @description A request names a verified org-wide address in upper case, with spaces around it, while the org
	 * stores it in lower case. Kern finds the address whatever its letter case and passes it to the flow as the sender.
	 *
	 * The address is mocked, so the flow's email action does not know it and cannot send. The message Salesforce gives
	 * for that reaches the errors of the request, and it shows the address reached the flow as the sender, in place of
	 * the running user. A real send proves that the stored spelling goes out.
	 */
	@IsTest
	private static void shouldSendFromTheStoredOrgWideAddressWhateverItsCase()
	{
		Foobar__c newFoobar = TST_Factory.insertFoobar();
		String storedAddress = newNoReplyAddress();
		registerOrgWideAddress(storedAddress, true);
		String requestedAddress = SURROUNDING_SPACES + storedAddress.toUpperCase() + SURROUNDING_SPACES;

		List<FLOW_SendEmail.DTO_Response> dtoResponses = sendEmails(new List<FLOW_SendEmail.DTO_Request> {newRequest(requestedAddress, newFoobar.Id)});

		FLOW_SendEmail.DTO_Response response = dtoResponses.iterator().next();
		assertNotRefused(response);
		assertFlowReceivedTheOrgWideAddress(response);
	}

	/**
	 * @description A request names a verified org-wide address that Salesforce's email action cannot send from. Here
	 * the address is mocked, so Salesforce does not know it; in a real org the same happens when the running user may
	 * not use the address.
	 *
	 * The flow keeps Salesforce's message and ends normally, and the request fails with that message. Kern adds no
	 * words of its own in front of it.
	 */
	@IsTest
	private static void shouldFailWithTheMessageOfSalesforceWhenTheFlowCannotSend()
	{
		Foobar__c newFoobar = TST_Factory.insertFoobar();
		String storedAddress = newNoReplyAddress();
		registerOrgWideAddress(storedAddress, true);

		List<FLOW_SendEmail.DTO_Response> dtoResponses = sendEmails(new List<FLOW_SendEmail.DTO_Request> {newRequest(storedAddress, newFoobar.Id)});

		FLOW_SendEmail.DTO_Response response = dtoResponses.iterator().next();
		assertNotRefused(response);
		assertFlowReceivedTheOrgWideAddress(response);
		if(UTIL_Email.getEmailDeliverabilityAccessLevel() == UTIL_Email.DeliverabilityAccessLevel.ALL_EMAIL)
		{
			Assert.isTrue(response.errors.startsWith(ORG_WIDE_ADDRESS_NOT_VALID), 'Expected the errors to be the message of Salesforce alone, got ' + response.errors);
		}
	}

	/**
	 * @description Two requests in one call fail in the flow with the same message from Salesforce. Kern logs that
	 * message once, not once for each request, and both requests still fail with it.
	 */
	@IsTest
	private static void shouldLogTheSameFlowMessageOnceForEachCall()
	{
		Foobar__c newFoobar = TST_Factory.insertFoobar();
		String storedAddress = newNoReplyAddress();
		registerOrgWideAddress(storedAddress, true);
		LOG_Builder.ignoreTestMode = true;

		List<FLOW_SendEmail.DTO_Response> dtoResponses = sendEmails
				(
						new List<FLOW_SendEmail.DTO_Request> {newRequest(storedAddress, newFoobar.Id), newRequest(storedAddress, newFoobar.Id)}
				);

		for(FLOW_SendEmail.DTO_Response response : dtoResponses)
		{
			Assert.isFalse(response.success, 'Expected each request to fail in the flow, got ' + JSON.serializePretty(response));
		}
		List<LogEntry__c> errorEntries = new List<LogEntry__c>();
		for(LogEntry__c logEntry : new SEL_LogEntry().findAllByMethod(INVOKE_FLOW_LOG_LOCATION))
		{
			if(logEntry.LogLevel__c == LoggingLevel.ERROR.name())
			{
				errorEntries.add(logEntry);
			}
		}
		Assert.areEqual(1, errorEntries.size(), 'Expected one error entry for the message both requests got, got ' + errorEntries);
	}

	/**
	 * @description A request sends to a Contact by its Id and asks Salesforce to save the email as an activity on the
	 * related record. The running user may read records of that object, but this record is not shared with the user,
	 * so Salesforce cannot save the activity.
	 *
	 * Salesforce then stops the send without a reason: the flow's message is only the text "null".
	 *
	 * The request fails all the same, because Kern reads the flow's sign that the send failed, not the message. It fails
	 * with Kern's own message in place of the text "null".
	 *
	 * The user may not see the folder of the package's test email template, so the user makes a template of its own in
	 * its personal folder.
	 */
	@IsTest
	private static void shouldFailWithAMessageOfItsOwnWhenSalesforceGivesNoReason()
	{
		User userWithoutRecordAccess = TST_Factory.newUserWithPermissionSet
				(
						SEL_Profile.PROFILE_STANDARD_USER,
						USER_WITHOUT_RECORD_ACCESS_COMPANY,
						READ_ONLY_PERMISSION_SET_NAME
				);
		Foobar__c recordNotShared;
		Contact recipient;
		System.runAs(new User(Id = UserInfo.getUserId()))
		{
			recordNotShared = TST_Factory.insertFoobar();
			recipient = (Contact)TST_Builder.of(Contact.SObjectType)
					.withDefaultedField(Contact.Email)
					.withOverride(Contact.OwnerId, userWithoutRecordAccess.Id)
					.withoutInsertion()
					.build();
			DML_Builder.newTransaction().withSystemMode().doInsert(recipient).execute();
		}
		String personalTemplateName = PERSONAL_TEMPLATE_NAME_START + UTIL_Random.randomAlphanumeric(RANDOM_PART_LENGTH);
		System.runAs(userWithoutRecordAccess)
		{
			TST_Builder.of(EmailTemplate.SObjectType)
					.withOverride(EmailTemplate.DeveloperName, personalTemplateName)
					.withOverride(EmailTemplate.Name, personalTemplateName)
					.withOverride(EmailTemplate.FolderId, userWithoutRecordAccess.Id)
					.withOverride(EmailTemplate.TemplateType, TEXT_TEMPLATE_TYPE)
					.withOverride(EmailTemplate.Subject, personalTemplateName)
					.withOverride(EmailTemplate.Body, personalTemplateName)
					.withOverride(EmailTemplate.IsActive, true)
					.build();
		}
		FLOW_SendEmail.DTO_Request request = newRequest(null, recordNotShared.Id);
		request.templateUniqueName = personalTemplateName;
		request.toAddress = recipient.Id;
		request.saveAsActivity = true;
		request.useStandardLogActivity = true;

		List<FLOW_SendEmail.DTO_Response> dtoResponses;
		System.runAs(userWithoutRecordAccess)
		{
			dtoResponses = sendEmails(new List<FLOW_SendEmail.DTO_Request> {request});
		}

		FLOW_SendEmail.DTO_Response response = dtoResponses.iterator().next();
		Assert.isFalse(response.success, 'Expected the request to fail when Salesforce cannot save the activity, got ' + JSON.serializePretty(response));
		if(UTIL_Email.getEmailDeliverabilityAccessLevel() == UTIL_Email.DeliverabilityAccessLevel.ALL_EMAIL)
		{
			Assert.areEqual(System.Label.SendEmail_FlowFailedWithoutMessage, response.errors, 'Expected Kern\'s own message in place of the text "null"');
		}
	}

	/**
	 * @description One call of five requests: a verified known address, an unknown address, a known address that is
	 * not verified, an empty address and a null address. Each request gets its own answer.
	 *
	 * The verified address reaches the flow as the sender. The unknown and the unverified address are refused, each
	 * with its own message. The two requests without a sender go from the running user. A named address never goes
	 * from the running user.
	 */
	@IsTest
	private static void shouldDecideTheSenderForEachRequestOfOneCall()
	{
		Foobar__c newFoobar = TST_Factory.insertFoobar();
		String knownAddress = newNoReplyAddress();
		String unknownAddress = UTIL_Random.randomEmail();
		String unverifiedAddress = newNoReplyAddress();
		registerOrgWideAddress(knownAddress, true);
		registerOrgWideAddress(unverifiedAddress, false);

		List<FLOW_SendEmail.DTO_Response> dtoResponses = sendEmails
				(
						new List<FLOW_SendEmail.DTO_Request>
						{
								newRequest(knownAddress, newFoobar.Id),
								newRequest(unknownAddress, newFoobar.Id),
								newRequest(unverifiedAddress, newFoobar.Id),
								newRequest(UTIL_String.EMPTY, newFoobar.Id),
								newRequest(null, newFoobar.Id)
						}
				);

		Assert.areEqual(MIXED_SENDER_REQUEST_COUNT, dtoResponses.size(), 'Expected one response for each request, got ' + dtoResponses);
		assertNotRefused(dtoResponses[0]);
		assertFlowReceivedTheOrgWideAddress(dtoResponses[0]);
		assertRefused(dtoResponses[1], String.format(System.Label.SendEmail_OrgWideAddressNotFound, new List<String> {unknownAddress}));
		assertRefused(dtoResponses[2], String.format(System.Label.SendEmail_OrgWideAddressNotVerified, new List<String> {unverifiedAddress}));
		assertSentFromTheRunningUser(dtoResponses[3]);
		assertSentFromTheRunningUser(dtoResponses[4]);
	}

	/**
	 * @description Checks that a request was refused before the flow was reached. The tests that call it make the flow
	 * fail if it is reached, so its failure text in the errors would show the refusal came too late.
	 *
	 * @param response The response of the refused request.
	 * @param expectedRefusal The refusal message the errors must contain.
	 */
	private static void assertRefused(FLOW_SendEmail.DTO_Response response, String expectedRefusal)
	{
		Assert.isFalse(response.success, 'Expected the request to be refused, got ' + JSON.serializePretty(response));
		Assert.isTrue(response.errors?.contains(expectedRefusal) == true, 'Expected the errors to contain "' + expectedRefusal + '", got ' + response.errors);
		Assert.isFalse(response.errors.contains(FLOW_INVOCATION_FAILED), 'Expected the refusal before the flow is reached, got ' + response.errors);
	}

	/**
	 * @description Checks that a request was not refused because of its sender: its errors hold none of the sender
	 * refusals. The check uses the part of each refusal before the address, so it finds a sender refusal whatever
	 * address it names.
	 *
	 * @param response The response of the request.
	 */
	private static void assertNotRefused(FLOW_SendEmail.DTO_Response response)
	{
		String errors = response.errors ?? UTIL_String.EMPTY;
		List<String> refusalLabels = new List<String>
		{
				System.Label.SendEmail_OrgWideAddressNotFound,
				System.Label.SendEmail_OrgWideAddressNotVerified
		};
		for(String refusalLabel : refusalLabels)
		{
			String refusalStart = refusalLabel.substringBefore(ADDRESS_PLACEHOLDER);
			Assert.isFalse(errors.contains(refusalStart), 'Expected no sender refusal "' + refusalStart + '", got ' + errors);
		}
	}

	/**
	 * @description Checks that a request that names no sender went from the running user: it was not refused, the flow's
	 * email action did not see an org-wide address, and the send succeeded. Where the org may not send all email, or
	 * its domain is not verified, a failed send is accepted.
	 *
	 * @param response The response of the request.
	 */
	private static void assertSentFromTheRunningUser(FLOW_SendEmail.DTO_Response response)
	{
		assertNotRefused(response);
		String errors = response.errors ?? UTIL_String.EMPTY;
		Assert.isFalse(errors.contains(ORG_WIDE_ADDRESS_NOT_VALID), 'Expected no org-wide sender, got ' + errors);
		Boolean isAllEmailAllowed = UTIL_Email.getEmailDeliverabilityAccessLevel() == UTIL_Email.DeliverabilityAccessLevel.ALL_EMAIL;
		Boolean isDomainNotVerified = errors.containsIgnoreCase(DOMAIN_WORD) && errors.containsIgnoreCase(VERIFIED_WORD);
		Assert.isTrue(response.success || !isAllEmailAllowed || isDomainNotVerified, 'Expected the send to succeed, got ' + JSON.serializePretty(response));
	}

	/**
	 * @description Checks that a request reached the flow with an org-wide address as the sender. The address is
	 * mocked, so the flow's email action does not know it and cannot send.
	 *
	 * Where the org may send all email, the request fails with the message Salesforce gives for an org-wide address it
	 * does not know. The flow keeps that message and ends normally, so the errors do not say that the flow failed.
	 *
	 * At a lower deliverability level the flow's answer was not measured, so nothing more is checked there: the caller
	 * checks with assertNotRefused that the request was not refused for its sender.
	 *
	 * @param response The response of the request.
	 */
	private static void assertFlowReceivedTheOrgWideAddress(FLOW_SendEmail.DTO_Response response)
	{
		if(UTIL_Email.getEmailDeliverabilityAccessLevel() != UTIL_Email.DeliverabilityAccessLevel.ALL_EMAIL)
		{
			return;
		}
		Assert.isFalse(response.success, 'Expected the send to fail for a mocked org-wide address, got ' + JSON.serializePretty(response));
		Assert.isTrue(response.errors?.contains(ORG_WIDE_ADDRESS_NOT_VALID) == true, 'Expected the flow to get the org-wide address as the sender, got ' + response.errors);
		Assert.isFalse(response.errors.contains(FLOW_INVOCATION_FAILED), 'Expected the flow to end normally and give back the message of Salesforce, got ' + response.errors);
	}

	/**
	 * @description Builds a request that sends the test template to the running user's email address.
	 *
	 * @param orgWideEmailAddress The sender address of the request, or null for none.
	 * @param whatId The Id of the record the template reads.
	 *
	 * @return The request.
	 */
	private static FLOW_SendEmail.DTO_Request newRequest(String orgWideEmailAddress, Id whatId)
	{
		FLOW_SendEmail.DTO_Request request = new FLOW_SendEmail.DTO_Request();
		request.orgWideEmailAddress = orgWideEmailAddress;
		request.templateUniqueName = SEL_EmailTemplate.TEST_EMAIL_TEMPLATE;
		request.toAddress = UserInfo.getUserEmail();
		request.whatId = whatId;
		return request;
	}

	/**
	 * @description Sends the requests in one call, between the start and the stop of the test.
	 *
	 * @param requests The requests to send.
	 *
	 * @return The responses, one for each request.
	 */
	private static List<FLOW_SendEmail.DTO_Response> sendEmails(List<FLOW_SendEmail.DTO_Request> requests)
	{
		Test.startTest();
		List<FLOW_SendEmail.DTO_Response> responses = FLOW_SendEmail.sendEmail(requests);
		Test.stopTest();
		return responses;
	}

	/**
	 * @description Makes a new org-wide address in lower case, with a random part, for a mocked address.
	 *
	 * @return The address.
	 */
	private static String newNoReplyAddress()
	{
		return NO_REPLY_ADDRESS_START + UTIL_Random.randomAlphanumeric(RANDOM_PART_LENGTH).toLowerCase() + EXAMPLE_DOMAIN;
	}

	/**
	 * @description Mocks an org-wide address, so the reads of the org's org-wide addresses find it.
	 *
	 * @param storedAddress The address as the org stores it.
	 * @param isVerified Whether the org has verified the address.
	 */
	private static void registerOrgWideAddress(String storedAddress, Boolean isVerified)
	{
		TST_Mock.of(OrgWideEmailAddress.SObjectType)
				.withOverride(OrgWideEmailAddress.Address, storedAddress)
				.withOverride(OrgWideEmailAddress.IsVerified, isVerified)
				.build();
	}
}
