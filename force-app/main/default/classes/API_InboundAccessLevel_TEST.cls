// SPDX-License-Identifier: Apache-2.0
/**
 * @description Tests when an inbound handler may change the access level of its own save. An inbound handler is the
 * class that handles a request sent to your org, and it saves its work through the transaction it extends. While that
 * save runs, a change of access level is refused, in a hook and in a method the framework calls from a hook. The
 * request then ends Failed with the refusal's message, as it does when a hook throws. Error handling that runs after
 * the save has ended may change the level, because no save is running then.
 *
 * @see API_Inbound
 * @see API_Dispatcher
 * @see DML_Transaction
 *
 * @author Jason van Beukering
 *
 * @group Web Services
 *
 * @date November 2026
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest(seeAllData=false isParallel=true)
private class API_InboundAccessLevel_TEST
{
	/**
	 * @description The path each test request is sent to.
	 */
	private static final String REQUEST_PATH = '/access-level/test';

	/**
	 * @description The route pattern of the settings the tests register, so a request to the request path finds them.
	 */
	private static final String ROUTE_PATH = '/access-level/*';

	/**
	 * @description The routing priority of the settings the tests register. Any value works, because each test registers
	 * one setting.
	 */
	private static final Integer ROUTE_PRIORITY = 100;

	/**
	 * @description The one field of the JSON body each test sends.
	 */
	private static final String BODY_FIELD = 'helloWorld';

	/**
	 * @description The message of the failure a test handler throws while it handles the request.
	 */
	private static final String MESSAGE_HANDLER_THREW = 'The handler threw on purpose';

	/**
	 * @description The message of the failure a test handler throws when its save starts.
	 */
	private static final String MESSAGE_SAVE_THREW = 'The save threw on purpose';

	/**
	 * @description A handler whose onCommitWorkStarting hook asks for user mode is refused. The request ends Failed with
	 * status 400, as a request whose hook throws does, and the call records the refusal's message.
	 */
	@IsTest
	private static void shouldRefuseALevelSetInAHandlersHook()
	{
		String serviceName = LevelChangingHookInbound.class.getName();
		registerSetting(serviceName);
		setupRequest();

		Test.startTest();
		API_Dispatcher.processInboundService(serviceName);
		Test.stopTest();

		SEL_ApiCall.assertServiceFailed(serviceName, DML_Transaction.MESSAGE_ACCESS_LEVEL_CHANGE_REFUSED);
		Assert.areEqual(API_Base.HTTP_BAD_REQUEST, RestContext.response.statusCode, 'Expected status 400, as for any hook that throws');
	}

	/**
	 * @description A handler whose updateResponseDTO asks for user mode is refused too. The framework calls that method
	 * from onCommitWorkFinishing, while the save runs, so the refusal follows the save and not only the hook methods. The
	 * request ends Failed and the call records the refusal's message.
	 */
	@IsTest
	private static void shouldRefuseALevelSetInAMethodAHookCalls()
	{
		String serviceName = LevelChangingResponseInbound.class.getName();
		registerSetting(serviceName);
		setupRequest();

		Test.startTest();
		API_Dispatcher.processInboundService(serviceName);
		Test.stopTest();

		SEL_ApiCall.assertServiceFailed(serviceName, DML_Transaction.MESSAGE_ACCESS_LEVEL_CHANGE_REFUSED);
		Assert.areEqual(API_Base.HTTP_BAD_REQUEST, RestContext.response.statusCode, 'Expected status 400, as for any hook that throws');
	}

	/**
	 * @description A handler whose processing throws, and whose handleError then asks for user mode, is not refused: its
	 * error handling runs when no save is running. The call ends Failed with the processing error alone.
	 */
	@IsTest
	private static void shouldLetAHandlerSetTheLevelInItsErrorHandling()
	{
		String serviceName = FailingProcessingInbound.class.getName();
		registerSetting(serviceName);
		setupRequest();

		Test.startTest();
		API_Dispatcher.processInboundService(serviceName);
		Test.stopTest();

		ApiCall__c failedCall = SEL_ApiCall.assertServiceFailed(serviceName, MESSAGE_HANDLER_THREW).iterator().next();
		Assert.isFalse(failedCall.ErrorMessages__c.contains(DML_Transaction.MESSAGE_ACCESS_LEVEL_CHANGE_REFUSED),
				'Expected no refusal in error handling that runs after the save, got ' + failedCall.ErrorMessages__c);
	}

	/**
	 * @description A handler whose save fails in a hook, and whose handleError then asks for user mode, is not refused.
	 * The failed save has returned before the error handling runs, so the level can be set again. The call ends Failed
	 * with the hook's error alone.
	 */
	@IsTest
	private static void shouldLetAHandlerSetTheLevelInItsErrorHandlingAfterItsSaveFailed()
	{
		String serviceName = FailingSaveInbound.class.getName();
		registerSetting(serviceName);
		setupRequest();

		Test.startTest();
		API_Dispatcher.processInboundService(serviceName);
		Test.stopTest();

		ApiCall__c failedCall = SEL_ApiCall.assertServiceFailed(serviceName, MESSAGE_SAVE_THREW).iterator().next();
		Assert.isFalse(failedCall.ErrorMessages__c.contains(DML_Transaction.MESSAGE_ACCESS_LEVEL_CHANGE_REFUSED),
				'Expected no refusal in error handling that runs after the failed save, got ' + failedCall.ErrorMessages__c);
	}

	/**
	 * @description Registers the inbound setting of a service through the test mock, routed to the test path.
	 *
	 * @param serviceName The handler class the setting names.
	 */
	private static void registerSetting(String serviceName)
	{
		TST_Factory.newInboundApiSetting(serviceName, ROUTE_PATH, ROUTE_PRIORITY, new Map<SObjectField, Object>());
	}

	/**
	 * @description Sets up a POST request to the test path, with a JSON body holding a random value.
	 */
	private static void setupRequest()
	{
		API_InboundTestHelper.setupRestContext();
		RestContext.request.requestURI = REQUEST_PATH;
		RestContext.request.requestBody = Blob.valueOf(JSON.serialize(new Map<String, Object> {BODY_FIELD => UTIL_Random.randomName()}));
	}

	/**
	 * @description An inbound handler whose onCommitWorkStarting hook asks for user mode while its save runs.
	 */
	public class LevelChangingHookInbound extends API_Inbound
	{
		/**
		 * @description Runs the framework's own step, then asks for user mode.
		 */
		public override void onCommitWorkStarting()
		{
			super.onCommitWorkStarting();
			setAccessLevel(System.AccessLevel.USER_MODE);
		}
	}

	/**
	 * @description An inbound handler whose updateResponseDTO asks for user mode. The framework calls that method from
	 * onCommitWorkFinishing, while the save runs.
	 */
	public class LevelChangingResponseInbound extends API_Inbound
	{
		/**
		 * @description Asks for user mode while the answer is prepared.
		 */
		public override void updateResponseDTO()
		{
			setAccessLevel(System.AccessLevel.USER_MODE);
		}
	}

	/**
	 * @description An inbound handler whose processing throws, and whose error handling then asks for user mode.
	 */
	public class FailingProcessingInbound extends API_Inbound
	{
		/**
		 * @description Fails while it handles the request.
		 */
		public override void processRequest()
		{
			throw new UTIL_Exceptions.IllegalStateException(MESSAGE_HANDLER_THREW);
		}

		/**
		 * @description Runs the framework's error handling, then asks for user mode.
		 *
		 * @param error The failure being handled.
		 */
		public override void handleError(Exception error)
		{
			super.handleError(error);
			setAccessLevel(System.AccessLevel.USER_MODE);
		}
	}

	/**
	 * @description An inbound handler whose save fails when it starts, and whose error handling then asks for user mode.
	 */
	public class FailingSaveInbound extends API_Inbound
	{
		/**
		 * @description Runs the framework's own step, then fails.
		 */
		public override void onCommitWorkStarting()
		{
			super.onCommitWorkStarting();
			throw new UTIL_Exceptions.IllegalStateException(MESSAGE_SAVE_THREW);
		}

		/**
		 * @description Runs the framework's error handling, then asks for user mode.
		 *
		 * @param error The failure being handled.
		 */
		public override void handleError(Exception error)
		{
			super.handleError(error);
			setAccessLevel(System.AccessLevel.USER_MODE);
		}
	}
}
