// SPDX-License-Identifier: Apache-2.0
/**
 * Copyright 2020 Google LLC
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 * https://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

/**
 * @description Test the behaviour of the base object
 * adapted from:[apex-trigger-actions-framework](https://github.com/mitchspano/trigger-actions-framework/blob/main/README.md#metadata-driven-trigger-actions)
 *
 * @see TRG_Base
 *
 * @author Jason van Beukering
 *
 * @group Triggers
 *
 * @date February 2026, November 2026
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs,PMD.CognitiveComplexity,PMD.CyclomaticComplexity')
@IsTest(seeAllData=false isParallel=true)
private class TRG_Base_TEST
{
	/**
	 * @description The object the bypass tests switch trigger handling off and on for. It is passed as text, to
	 * exercise the bypass methods that take a name instead of an object type. The action bypass tests reuse the same
	 * text as a stand-in action name; no action of that name needs to exist.
	 */
	private static final String OBJECT_NAME = SEL_Foobar.OBJECT_NAME;

	/**
	 * @description The bare class name of a trigger action the package ships, written as plain text on purpose. It is
	 * the name a developer would type, without any package prefix. The tests check it reaches the same action as the
	 * full class name in every org.
	 */
	private static final String PACKAGED_ACTION_BARE_CLASS_NAME = 'TRG_AsyncChainRunTransition';

	/**
	 * @description A trigger action class name that no trigger action record uses.
	 */
	private static final String UNREGISTERED_ACTION_CLASS_NAME = 'TRG_NoSuchActionAnywhere';

	/**
	 * @description A name that is not one of the bypass actions BYPASS, CLEAR or CLEAR_ALL.
	 */
	private static final String UNKNOWN_BYPASS_ACTION_NAME = 'PAUSE';

	/**
	 * @description Tests that before execution of trigger works as expected
	 *
	 * @see IF_Trigger.BeforeInsert
	 */
	@IsTest
	private static void beforeInsert()
	{
		assertTriggerExecuted(TriggerOperation.BEFORE_INSERT);
	}

	/**
	 * @description Checks that the trigger execute for the given operation
	 *
	 * @param operation The operation to simulate
	 */
	private static void assertTriggerExecuted(TriggerOperation operation)
	{
		TestTriggerAction testAction = setupTestConditions(operation);

		Test.startTest();

		testAction.run();

		Test.stopTest();

		Assert.isTrue(testAction.hasBeenExecuted, 'Trigger Action was not executed');
	}

	/**
	 * @description Will setup the relevant test data and object for executing trigger action
	 *
	 * @param operation The trigger operation to configure for
	 *
	 * @return Initialized Test Trigger Action
	 */
	private static TestTriggerAction setupTestConditions(TriggerOperation operation)
	{
		Foobar__c newFoobar = TST_Factory.newFoobar();
		newFoobar.Id = operation == TriggerOperation.BEFORE_INSERT ? null : UTIL_Random.randomId(Foobar__c.SObjectType);

		List<SObject> newFoobars = new List<SObject> {newFoobar};

		TestTriggerAction testAction = new TestTriggerAction();

		testAction.context = operation;

		switch on operation
		{
			when BEFORE_INSERT, AFTER_INSERT, AFTER_DELETE, BEFORE_DELETE
			{
				testAction.triggerNew = newFoobars;
			}
			when else
			{
				testAction.triggerNew = newFoobars;
				testAction.triggerOld = newFoobars;
			}
		}

		return testAction;
	}

	/**
	 * @description Tests that before execution of trigger works as expected
	 *
	 * @see IF_Trigger.AfterInsert
	 */
	@IsTest
	private static void afterInsert()
	{
		assertTriggerExecuted(TriggerOperation.AFTER_INSERT);
	}

	/**
	 * @description Tests that before execution of trigger works as expected
	 *
	 * @see IF_Trigger.BeforeUpdate
	 */
	@IsTest
	private static void beforeUpdate()
	{
		assertTriggerExecuted(TriggerOperation.BEFORE_UPDATE);
	}

	/**
	 * @description Tests that before execution of trigger works as expected
	 *
	 * @see IF_Trigger.AfterUpdate
	 */
	@IsTest
	private static void afterUpdate()
	{
		assertTriggerExecuted(TriggerOperation.AFTER_UPDATE);
	}

	/**
	 * @description Tests that before execution of trigger works as expected
	 *
	 * @see IF_Trigger.BeforeDelete
	 */
	@IsTest
	private static void beforeDelete()
	{
		assertTriggerExecuted(TriggerOperation.BEFORE_DELETE);
	}

	/**
	 * @description Tests that before execution of trigger works as expected
	 *
	 * @see IF_Trigger.AfterDelete
	 */
	@IsTest
	private static void afterDelete()
	{
		assertTriggerExecuted(TriggerOperation.AFTER_DELETE);
	}

	/**
	 * @description Tests that before execution of trigger works as expected
	 *
	 * @see IF_Trigger.AfterUndelete
	 */
	@IsTest
	private static void afterUndelete()
	{
		assertTriggerExecuted(TriggerOperation.AFTER_UNDELETE);
	}

	/**
	 * @description Will check if the class that's being executed is not support relevant interface
	 */
	@IsTest
	private static void invalidType()
	{
		TRG_Base baseObject = new TRG_Base();

		baseObject.context = TriggerOperation.BEFORE_INSERT;
		baseObject.triggerNew = TST_Factory.newFoobars(1);
		try
		{
			Test.startTest();

			baseObject.run();

			Test.stopTest();

			Assert.fail('Expected an exception to be thrown');
		}
		catch(Exception error)
		{
			Assert.isInstanceOfType(error, TypeException.class, 'Invalid Exception Type thrown');
		}
	}

	/**
	 * @description Tests that an exception is thrown when run() is called outside of a trigger context
	 */
	@IsTest
	private static void runFail()
	{
		try
		{
			Test.startTest();

			new TestTriggerAction().run();

			Test.stopTest();

			Assert.fail('Expected an Exception to be thrown');
		}
		catch(Exception error)
		{
			Assert.isInstanceOfType(error, UTIL_Exceptions.IllegalStateException.class, 'Incorrect exception type');
			Assert.areEqual(TRG_Base.HANDLER_OUTSIDE_TRIGGER_MESSAGE, error.getMessage(), 'Incorrect exception message');
		}
	}

	/**
	 * @description Checks to see if a trigger is bypassed whether it will run
	 *
	 * @see TRG_Base.bypass
	 * @see TRG_Base.run
	 */
	@IsTest
	private static void bypassed()
	{
		TestTriggerAction testAction = setupTestConditions(TriggerOperation.BEFORE_INSERT);
		TRG_Base.bypass(OBJECT_NAME);

		Test.startTest();

		testAction.run();

		Test.stopTest();

		Assert.isFalse(testAction.hasBeenExecuted, 'Action should not have run');
	}

	/**
	 * @description Checks that an action can be bypassed and bypasses can be cleared based on object
	 *
	 * @see TRG_Base.bypass
	 * @see TRG_Base.clearBypass
	 */
	@IsTest
	private static void bypassOnObject()
	{
		Test.startTest();

		TRG_Base.bypass(OBJECT_NAME);

		Assert.isTrue(TRG_Base.BYPASSED_OBJECTS.contains(OBJECT_NAME), 'Action was not bypassed');

		TRG_Base.clearBypass(OBJECT_NAME);

		Assert.isTrue(TRG_Base.BYPASSED_OBJECTS.isEmpty(), 'Bypass was not cleared');

		Test.stopTest();
	}

	/**
	 * @description Checks to see if an is bypassed
	 *
	 * @see TRG_Base.isBypassed
	 */
	@IsTest
	private static void isBypassed()
	{
		TRG_Base.bypass(OBJECT_NAME);

		Test.startTest();

		Boolean isBypassed = TRG_Base.isBypassed(OBJECT_NAME);

		Test.stopTest();

		Assert.isTrue(isBypassed, 'Action not reported as bypassed');
	}

	/**
	 * @description Checks to see if all bypasses set are cleared
	 *
	 * @see TRG_Base.clearAllBypasses
	 */
	@IsTest
	private static void clearAllBypasses()
	{
		TRG_Base.bypass(OBJECT_NAME);
		Test.startTest();

		TRG_Base.clearAllBypasses();

		Test.stopTest();

		Assert.isTrue(TRG_Base.BYPASSED_OBJECTS.isEmpty(), 'Bypasses not cleared');
	}

	/**
	 * @description Tests that the type-safe bypass overload correctly bypasses trigger actions.
	 *
	 * @see TRG_Base.bypass(SObjectType)
	 */
	@IsTest
	private static void shouldBypassUsingSObjectType()
	{
		TestTriggerAction testAction = setupTestConditions(TriggerOperation.BEFORE_INSERT);

		TRG_Base.bypass(Foobar__c.SObjectType);

		Test.startTest();

		testAction.run();

		Test.stopTest();

		Assert.isFalse(testAction.hasBeenExecuted, 'Action should not have run');
	}

	/**
	 * @description Tests that the type-safe isBypassed overload returns correct status.
	 *
	 * @see TRG_Base.isBypassed(SObjectType)
	 */
	@IsTest
	private static void shouldReportBypassedUsingSObjectType()
	{
		TRG_Base.bypass(Foobar__c.SObjectType);

		Test.startTest();

		Boolean isBypassed = TRG_Base.isBypassed(Foobar__c.SObjectType);

		Test.stopTest();

		Assert.isTrue(isBypassed, 'Action not reported as bypassed');
	}

	/**
	 * @description Tests that the type-safe clearBypass overload clears a bypass set via SObjectType.
	 *
	 * @see TRG_Base.bypass(SObjectType)
	 * @see TRG_Base.clearBypass(SObjectType)
	 */
	@IsTest
	private static void shouldClearBypassUsingSObjectType()
	{
		TRG_Base.bypass(Foobar__c.SObjectType);

		Test.startTest();

		TRG_Base.clearBypass(Foobar__c.SObjectType);

		Test.stopTest();

		Assert.isFalse(TRG_Base.isBypassed(Foobar__c.SObjectType), 'Bypass was not cleared');
	}

	/**
	 * @description Tests that string-based and SObjectType-based bypass APIs are interoperable.
	 *
	 * @see TRG_Base.bypass(SObjectType)
	 * @see TRG_Base.isBypassed(String)
	 */
	@IsTest
	private static void shouldInteroperateBetweenStringAndSObjectType()
	{
		TRG_Base.bypass(Foobar__c.SObjectType);

		Test.startTest();

		Boolean bypassedViaString = TRG_Base.isBypassed(OBJECT_NAME);
		Boolean bypassedViaType = TRG_Base.isBypassed(Foobar__c.SObjectType);

		Test.stopTest();

		Assert.isTrue(bypassedViaString, 'String-based check should detect SObjectType-based bypass');
		Assert.isTrue(bypassedViaType, 'SObjectType-based check should detect SObjectType-based bypass');
	}

	/**
	 * @description Tests that an action can be bypassed and the bypass status is reported correctly
	 *
	 * @see TRG_Base.bypassAction
	 * @see TRG_Base.isActionBypassed
	 */
	@IsTest
	private static void bypassAction()
	{
		Test.startTest();

		TRG_Base.bypassAction(OBJECT_NAME);

		Test.stopTest();

		Assert.isTrue(TRG_Base.isActionBypassed(OBJECT_NAME), 'Action should be bypassed');
	}

	/**
	 * @description Tests that a specific action bypass can be cleared
	 *
	 * @see TRG_Base.bypassAction
	 * @see TRG_Base.clearActionBypass
	 */
	@IsTest
	private static void clearActionBypass()
	{
		TRG_Base.bypassAction(OBJECT_NAME);

		Test.startTest();

		TRG_Base.clearActionBypass(OBJECT_NAME);

		Test.stopTest();

		Assert.isFalse(TRG_Base.isActionBypassed(OBJECT_NAME), 'Action bypass should be cleared');
	}

	/**
	 * @description Tests that all action bypasses can be cleared at once
	 *
	 * @see TRG_Base.bypassAction
	 * @see TRG_Base.clearAllActionBypasses
	 */
	@IsTest
	private static void clearAllActionBypasses()
	{
		TRG_Base.bypassAction(OBJECT_NAME);

		Test.startTest();

		TRG_Base.clearAllActionBypasses();

		Test.stopTest();

		Assert.isFalse(TRG_Base.isActionBypassed(OBJECT_NAME), 'Action bypass should be cleared');
	}

	/**
	 * @description Tests that the triggerOldMap lazy property is accessible
	 *
	 * @see TRG_Base.triggerOldMap
	 */
	@IsTest
	private static void triggerOldMap()
	{
		TestTriggerAction testAction = new TestTriggerAction();

		Foobar__c record = TST_Factory.newFoobar();
		record.Id = UTIL_Random.randomId(Foobar__c.SObjectType);

		testAction.triggerOldMap = new Map<Id, SObject> {record.Id => record};

		Test.startTest();

		Map<Id, SObject> oldMap = testAction.triggerOldMap;

		Test.stopTest();

		Assert.isNotNull(oldMap, 'triggerOldMap should not be null');
		Assert.areEqual(1, oldMap.size(), 'triggerOldMap should contain the record');
	}

	/**
	 * @description Tests that validateSingleRequest passes for exactly one request
	 *
	 * @see TRG_Base.validateSingleRequest
	 */
	@IsTest
	private static void validateSingleRequestPasses()
	{
		try
		{
			Test.startTest();

			TRG_Base.validateSingleRequest(1, 'TestClass');

			Test.stopTest();
		}
		catch(Exception error)
		{
			Assert.fail('validateSingleRequest should not throw for valid size of 1: ' + error.getMessage());
		}
	}

	/**
	 * @description Tests that validateSingleRequest throws for zero requests
	 *
	 * @see TRG_Base.validateSingleRequest
	 */
	@IsTest
	private static void validateSingleRequestFailsForZero()
	{
		try
		{
			Test.startTest();

			TRG_Base.validateSingleRequest(0, 'TestClass');

			Test.stopTest();

			Assert.fail('Expected IllegalArgumentException');
		}
		catch(Exception error)
		{
			Assert.isInstanceOfType(error, IllegalArgumentException.class, 'Incorrect exception type');
			Assert.isTrue(error.getMessage().contains('TestClass'), 'Error should reference the class name');
		}
	}

	/**
	 * @description Tests that the BypassType-dispatching bypass overload works for OBJECT_NAME.
	 *
	 * @see TRG_Base.bypass
	 */
	@IsTest
	private static void shouldBypassUsingBypassTypeObjectName()
	{
		Test.startTest();

		TRG_Base.bypass(OBJECT_NAME, TRG_Base.BypassType.OBJECT_NAME);

		Test.stopTest();

		Assert.isTrue(TRG_Base.isBypassed(OBJECT_NAME), 'Object should be bypassed');
	}

	/**
	 * @description Tests that the BypassType-dispatching bypass overload works for CLASS_NAME.
	 *
	 * @see TRG_Base.bypass
	 */
	@IsTest
	private static void shouldBypassUsingBypassTypeClassName()
	{
		Test.startTest();

		TRG_Base.bypass('TRG_SetFoobarDefaults', TRG_Base.BypassType.CLASS_NAME);

		Test.stopTest();

		Assert.isTrue(TRG_Base.isActionBypassed('TRG_SetFoobarDefaults'), 'Action should be bypassed');
	}

	/**
	 * @description Tests that the BypassType-dispatching isBypassed overload works for both types.
	 *
	 * @see TRG_Base.isBypassed
	 */
	@IsTest
	private static void shouldCheckBypassedUsingBypassType()
	{
		TRG_Base.bypass(OBJECT_NAME);
		TRG_Base.bypassAction('TRG_SetFoobarDefaults');

		Test.startTest();

		Boolean objectBypassed = TRG_Base.isBypassed(OBJECT_NAME, TRG_Base.BypassType.OBJECT_NAME);
		Boolean actionBypassed = TRG_Base.isBypassed('TRG_SetFoobarDefaults', TRG_Base.BypassType.CLASS_NAME);

		Test.stopTest();

		Assert.isTrue(objectBypassed, 'Object should be bypassed');
		Assert.isTrue(actionBypassed, 'Action should be bypassed');
	}

	/**
	 * @description Tests that the BypassType-dispatching clearBypass overload works for both types.
	 *
	 * @see TRG_Base.clearBypass
	 */
	@IsTest
	private static void shouldClearBypassUsingBypassType()
	{
		TRG_Base.bypass(OBJECT_NAME);
		TRG_Base.bypassAction('TRG_SetFoobarDefaults');

		Test.startTest();

		TRG_Base.clearBypass(OBJECT_NAME, TRG_Base.BypassType.OBJECT_NAME);
		TRG_Base.clearBypass('TRG_SetFoobarDefaults', TRG_Base.BypassType.CLASS_NAME);

		Test.stopTest();

		Assert.isFalse(TRG_Base.isBypassed(OBJECT_NAME), 'Object bypass should be cleared');
		Assert.isFalse(TRG_Base.isActionBypassed('TRG_SetFoobarDefaults'), 'Action bypass should be cleared');
	}

	/**
	 * @description Tests that the BypassType-dispatching clearAllBypasses overload works for both types.
	 *
	 * @see TRG_Base.clearAllBypasses
	 */
	@IsTest
	private static void shouldClearAllBypassesUsingBypassType()
	{
		TRG_Base.bypass(OBJECT_NAME);
		TRG_Base.bypassAction('TRG_SetFoobarDefaults');

		Test.startTest();

		TRG_Base.clearAllBypasses(TRG_Base.BypassType.OBJECT_NAME);
		TRG_Base.clearAllBypasses(TRG_Base.BypassType.CLASS_NAME);

		Test.stopTest();

		Assert.isFalse(TRG_Base.isBypassed(OBJECT_NAME), 'Object bypasses should be cleared');
		Assert.isFalse(TRG_Base.isActionBypassed('TRG_SetFoobarDefaults'), 'Action bypasses should be cleared');
	}

	/**
	 * @description Tests that resolveBypassType returns OBJECT_NAME for valid input
	 *
	 * @see TRG_Base.resolveBypassType
	 */
	@IsTest
	private static void resolveBypassTypeReturnsObjectName()
	{
		Test.startTest();

		TRG_Base.BypassType result = TRG_Base.resolveBypassType('OBJECT_NAME');

		Test.stopTest();

		Assert.areEqual(TRG_Base.BypassType.OBJECT_NAME, result, 'Should return OBJECT_NAME');
	}

	/**
	 * @description Tests that resolveBypassType throws for invalid input
	 *
	 * @see TRG_Base.resolveBypassType
	 */
	@IsTest
	private static void resolveBypassTypeThrowsForInvalid()
	{
		try
		{
			Test.startTest();

			TRG_Base.resolveBypassType('INVALID');

			Test.stopTest();

			Assert.fail('Expected exception for invalid bypass type');
		}
		catch(Exception error)
		{
			Assert.areEqual(TRG_Base.ERROR_INVALID_BYPASS_TYPE, error.getMessage(), 'Should have user-friendly error message');
		}
	}

	/**
	 * @description Tests that resolveBypassAction turns the name of each bypass action into that action. Every value
	 * of the BypassAction list is passed by its name and must come back as the same value.
	 *
	 * @see TRG_Base.resolveBypassAction
	 */
	@IsTest
	private static void shouldResolveEveryBypassActionName()
	{
		for(TRG_Base.BypassAction expectedAction : TRG_Base.BypassAction.values())
		{
			TRG_Base.BypassAction resolvedAction = TRG_Base.resolveBypassAction(expectedAction.name());

			Assert.areEqual(expectedAction, resolvedAction, 'Expected the name ' + expectedAction.name() + ' to resolve to its bypass action, got ' + resolvedAction);
		}
	}

	/**
	 * @description Tests that resolveBypassAction refuses a name that is not a bypass action. The error must carry the
	 * message that lists the valid action names.
	 *
	 * @see TRG_Base.resolveBypassAction
	 */
	@IsTest
	private static void shouldThrowWhenTheBypassActionNameIsNotValid()
	{
		try
		{
			TRG_Base.resolveBypassAction(UNKNOWN_BYPASS_ACTION_NAME);
			Assert.fail('Expected an exception for the bypass action name ' + UNKNOWN_BYPASS_ACTION_NAME);
		}
		catch(Exception error)
		{
			Assert.isInstanceOfType(error, NoSuchElementException.class, 'Expected a NoSuchElementException, got ' + error.getTypeName());
			Assert.areEqual(TRG_Base.ERROR_INVALID_BYPASS_ACTION, error.getMessage(), 'Expected the message that lists the valid bypass actions, got ' + error.getMessage());
		}
	}

	/**
	 * @description Class to check the behaviour of a trigger action
	 */
	private class TestTriggerAction extends TRG_Base implements IF_Trigger.BeforeInsert, IF_Trigger.AfterInsert,
			IF_Trigger.BeforeUpdate, IF_Trigger.AfterUpdate, IF_Trigger.BeforeDelete,
			IF_Trigger.AfterDelete, IF_Trigger.AfterUndelete
	{
		/**
		 * @description Indicates if the relevant interface method was called
		 */
		public Boolean hasBeenExecuted = false;

		/**
		 * @description Notes that the action was called for the before insert step. It does nothing to the records,
		 * so a test can tell from hasBeenExecuted alone whether the step ran.
		 *
		 * @param newList The records being inserted; not read.
		 */
		public void beforeInsert(List<SObject> newList)
		{
			this.hasBeenExecuted = true;
		}

		/**
		 * @description Notes that the action was called for the after insert step. It does nothing to the records,
		 * so a test can tell from hasBeenExecuted alone whether the step ran.
		 *
		 * @param newList The records that were inserted; not read.
		 */
		public void afterInsert(List<SObject> newList)
		{
			this.hasBeenExecuted = true;
		}

		/**
		 * @description Notes that the action was called for the before update step. It does nothing to the records,
		 * so a test can tell from hasBeenExecuted alone whether the step ran.
		 *
		 * @param newList The records with their new values; not read.
		 * @param oldList The records with the values they had before the update; not read.
		 */
		public void beforeUpdate(List<SObject> newList, List<SObject> oldList)
		{
			this.hasBeenExecuted = true;
		}

		/**
		 * @description Notes that the action was called for the after update step. It does nothing to the records,
		 * so a test can tell from hasBeenExecuted alone whether the step ran.
		 *
		 * @param newList The records with their new values; not read.
		 * @param oldList The records with the values they had before the update; not read.
		 */
		public void afterUpdate(List<SObject> newList, List<SObject> oldList)
		{
			this.hasBeenExecuted = true;
		}

		/**
		 * @description Notes that the action was called for the before delete step. It does nothing to the records,
		 * so a test can tell from hasBeenExecuted alone whether the step ran.
		 *
		 * @param oldList The records being deleted; not read.
		 */
		public void beforeDelete(List<SObject> oldList)
		{
			this.hasBeenExecuted = true;
		}

		/**
		 * @description Notes that the action was called for the after delete step. It does nothing to the records,
		 * so a test can tell from hasBeenExecuted alone whether the step ran.
		 *
		 * @param oldList The records that were deleted; not read.
		 */
		public void afterDelete(List<SObject> oldList)
		{
			this.hasBeenExecuted = true;
		}

		/**
		 * @description Notes that the action was called for the after undelete step. It does nothing to the
		 * records, so a test can tell from hasBeenExecuted alone whether the step ran.
		 *
		 * @param newList The records that were restored; not read.
		 */
		public void afterUndelete(List<SObject> newList)
		{
			this.hasBeenExecuted = true;
		}
	}

	/**
	 * @description Tests that triggerNew and triggerOldMap return null when accessed outside trigger context.
	 */
	@IsTest
	private static void shouldReturnNullForTriggerContextOutsideTrigger()
	{
		TRG_Base handler = new TRG_Base();

		Assert.isNull(handler.triggerNew, 'triggerNew should be null outside trigger context');
		Assert.isNull(handler.triggerOldMap, 'triggerOldMap should be null outside trigger context');
	}

	/**
	 * @description Tests that `setBypassReason` latches a reason string that flows into every
	 * subsequent bypass audit log entry until explicitly cleared.
	 *
	 * @see TRG_Base.setBypassReason
	 */
	@IsTest
	private static void setBypassReasonShouldLatchReasonForAuditLogs()
	{
		LOG_Builder.ignoreTestMode = true;

		TRG_Base.setBypassReason('Customer data migration');
		TRG_Base.bypass(OBJECT_NAME);
		TRG_Base.bypassAction('SomeAction');

		Assert.areEqual('Customer data migration', UTIL_BypassAudit.bypassReason, 'Reason should persist across bypass calls');
		Assert.isTrue(TRG_Base.isBypassed(OBJECT_NAME), 'Object bypass should still take effect');
		Assert.isTrue(TRG_Base.isActionBypassed('SomeAction'), 'Action bypass should still take effect');
	}

	/**
	 * @description Tests that passing a blank reason to `setBypassReason` clears the latched
	 * reason so subsequent audit log entries omit the reason context.
	 *
	 * @see TRG_Base.setBypassReason
	 */
	@IsTest
	private static void setBypassReasonWithNullShouldClearLatchedReason()
	{
		TRG_Base.setBypassReason('Initial');
		TRG_Base.setBypassReason(null);

		Assert.isNull(UTIL_BypassAudit.bypassReason, 'Null reason should clear the latched value');
	}

	/**
	 * @description Tests that `TRG_Base.bypass(SObjectType)` emits a `trigger-object` audit entry
	 * recording the SObject API name as the target. Closes the CAP-055 documented edge case for
	 * the trigger object-bypass surface.
	 *
	 * @see TRG_Base.bypass
	 * @see UTIL_BypassAudit.emit
	 */
	@IsTest
	private static void shouldEmitBypassAuditOnTriggerObjectBypass()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		Test.startTest();
		TRG_Base.bypass(Foobar__c.SObjectType);
		Test.stopTest();

		Map<String, Object> context = findTriggerAuditContext(SEL_Foobar.OBJECT_NAME, UTIL_BypassAudit.SURFACE_TRIGGER_OBJECT);
		Assert.isNotNull(context, 'bypass(SObjectType) should emit a trigger-object audit entry');
		Assert.areEqual(UTIL_BypassAudit.ACTION_BYPASS, context.get(UTIL_BypassAudit.CONTEXT_ACTION), 'Action should be BYPASS');
	}

	/**
	 * @description Tests that `TRG_Base.bypassAction(String)` emits a `trigger-action` audit
	 * entry recording, as the target, the class name of the trigger action the given name stands for (with the
	 * package prefix where the package has one). Closes the CAP-055 documented edge case for the trigger action-class
	 * bypass surface.
	 *
	 * @see TRG_Base.bypassAction
	 * @see UTIL_BypassAudit.emit
	 */
	@IsTest
	private static void shouldEmitBypassAuditOnTriggerActionBypass()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		Test.startTest();
		TRG_Base.bypassAction('TRG_SetFoobarDefaults');
		Test.stopTest();

		Map<String, Object> context = findTriggerAuditContext(TRG_SetFoobarDefaults.class.getName(), UTIL_BypassAudit.SURFACE_TRIGGER_ACTION);
		Assert.isNotNull(context, 'bypassAction should emit a trigger-action audit entry');
		Assert.areEqual(UTIL_BypassAudit.ACTION_BYPASS, context.get(UTIL_BypassAudit.CONTEXT_ACTION), 'Action should be BYPASS');
	}

	/**
	 * @description Tests that `TRG_Base.bypassAction(String)` flags the audit entry when the
	 * target matches no registered `TriggerAction__mdt` row — the fail-open case where a typo'd
	 * or wrongly-namespaced name audits a bypass that never takes effect.
	 *
	 * @see TRG_Base.bypassAction
	 * @see SEL_TriggerAction.isRegisteredActionClassName
	 */
	@IsTest
	private static void shouldAnnotateActionBypassAuditWhenTargetMatchesNoRegisteredAction()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		TriggerAction__mdt registered = (TriggerAction__mdt)TST_Builder.of(TriggerAction__mdt.SObjectType)
				.withOverride(TriggerAction__mdt.ApexClassName__c, 'TRG_SetFoobarDefaults')
				.withoutInsertion()
				.build();
		QRY_Builder.setMock(TriggerAction__mdt.SObjectType, new List<TriggerAction__mdt> {registered});

		Test.startTest();
		TRG_Base.bypassAction('TRG_NoSuchActionAnywhere');
		Test.stopTest();

		Map<String, Object> context = findTriggerAuditContext('TRG_NoSuchActionAnywhere', UTIL_BypassAudit.SURFACE_TRIGGER_ACTION);
		Assert.isNotNull(context, 'bypassAction should still emit a trigger-action audit entry for an unmatched target');
		Assert.areEqual('true', String.valueOf(context.get(UTIL_BypassAudit.CONTEXT_UNMATCHED_TARGET)),
				'An action bypass whose target matches no registered TriggerAction__mdt row should carry the unmatched flag');
	}

	/**
	 * @description Tests that `TRG_Base.bypassAction(String)` does not flag the audit entry when
	 * the target matches a registered row, regardless of casing.
	 *
	 * @see TRG_Base.bypassAction
	 * @see SEL_TriggerAction.isRegisteredActionClassName
	 */
	@IsTest
	private static void shouldNotAnnotateActionBypassAuditWhenTargetIsRegistered()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		TriggerAction__mdt registered = (TriggerAction__mdt)TST_Builder.of(TriggerAction__mdt.SObjectType)
				.withOverride(TriggerAction__mdt.ApexClassName__c, 'TRG_SetFoobarDefaults')
				.withoutInsertion()
				.build();
		QRY_Builder.setMock(TriggerAction__mdt.SObjectType, new List<TriggerAction__mdt> {registered});

		Test.startTest();
		TRG_Base.bypassAction('trg_setfoobardefaults');
		Test.stopTest();

		Map<String, Object> context = findTriggerAuditContext('trg_setfoobardefaults', UTIL_BypassAudit.SURFACE_TRIGGER_ACTION);
		Assert.isNotNull(context, 'bypassAction should emit a trigger-action audit entry');
		Assert.isNull(context.get(UTIL_BypassAudit.CONTEXT_UNMATCHED_TARGET),
				'A registered target (any casing) should not carry the unmatched flag');
	}

	/**
	 * @description Tests that action bypass keys match case-insensitively, mirroring Apex
	 * class-name semantics — a bypass set with one casing must suppress a dispatcher check
	 * using another.
	 *
	 * @see TRG_Base.bypassAction
	 * @see TRG_Base.isActionBypassed
	 */
	@IsTest
	private static void shouldMatchActionBypassCaseInsensitively()
	{
		Test.startTest();
		TRG_Base.bypassAction('trg_setfoobardefaults');
		Boolean isBypassed = TRG_Base.isActionBypassed('TRG_SETFOOBARDEFAULTS');
		Test.stopTest();

		Assert.isTrue(isBypassed, 'Action bypass keys should match case-insensitively (Apex class names are case-insensitive)');
	}

	/**
	 * @description Tests that `TRG_Base.clearActionBypass(String)` removes a bypass regardless of
	 * the casing used when it was set.
	 *
	 * @see TRG_Base.clearActionBypass
	 */
	@IsTest
	private static void shouldClearActionBypassCaseInsensitively()
	{
		TRG_Base.bypassAction('trg_setfoobardefaults');

		Test.startTest();
		TRG_Base.clearActionBypass('TRG_SetFoobarDefaults');
		Test.stopTest();

		Assert.isFalse(TRG_Base.isActionBypassed('trg_setfoobardefaults'),
				'clearActionBypass should remove the bypass regardless of casing');
	}

	/**
	 * @description Tests that a bypass by the bare class name of an action the package ships reaches the action by its
	 * full class name, which is also the name the trigger dispatcher checks. It proves the rule only in an org whose
	 * trigger action records carry the package prefix, as an installed package's do; elsewhere the two names are the same.
	 *
	 * @see TRG_Base.bypassAction
	 * @see TRG_Base.isActionBypassed
	 * @see TRG_Base.isRegisteredActionBypassed
	 */
	@IsTest
	private static void shouldBypassPackagedActionByBareClassName()
	{
		String fullClassName = TRG_AsyncChainRunTransition.class.getName();

		Test.startTest();
		TRG_Base.bypassAction(PACKAGED_ACTION_BARE_CLASS_NAME);
		Test.stopTest();

		Assert.isTrue(TRG_Base.isActionBypassed(fullClassName), 'Expected a bypass by the bare class name to reach the action by its full name');
		Assert.isTrue(TRG_Base.isRegisteredActionBypassed(fullClassName), 'Expected the trigger dispatcher check to see the bypass made by the bare class name');
	}

	/**
	 * @description Tests that a bypass by the full class name of an action the package ships is found by its bare class
	 * name. It proves the rule only in an org whose trigger action records carry the package prefix, as an installed
	 * package's do; elsewhere the two names are the same.
	 *
	 * @see TRG_Base.bypassAction
	 * @see TRG_Base.isActionBypassed
	 */
	@IsTest
	private static void shouldFindPackagedActionBypassByBareClassName()
	{
		TRG_Base.bypassAction(TRG_AsyncChainRunTransition.class.getName());

		Test.startTest();
		Boolean isBypassed = TRG_Base.isActionBypassed(PACKAGED_ACTION_BARE_CLASS_NAME);
		Test.stopTest();

		Assert.isTrue(isBypassed, 'Expected the bare class name to find a bypass made by the full class name');
	}

	/**
	 * @description Tests that clearing a bypass by the bare class name of an action the package ships removes a bypass
	 * made by its full class name. It proves the rule only in an org whose trigger action records carry the package
	 * prefix, as an installed package's do; elsewhere the two names are the same.
	 *
	 * @see TRG_Base.clearActionBypass
	 */
	@IsTest
	private static void shouldClearPackagedActionBypassByBareClassName()
	{
		String fullClassName = TRG_AsyncChainRunTransition.class.getName();
		TRG_Base.bypassAction(fullClassName);

		Test.startTest();
		TRG_Base.clearActionBypass(PACKAGED_ACTION_BARE_CLASS_NAME);
		Test.stopTest();

		Assert.isFalse(TRG_Base.isActionBypassed(fullClassName), 'Expected clearing by the bare class name to remove the bypass');
		Assert.isFalse(TRG_Base.isRegisteredActionBypassed(fullClassName), 'Expected the trigger dispatcher check to see the bypass is gone');
	}

	/**
	 * @description Tests that a name no trigger action record uses is kept exactly as given, so the trigger dispatcher
	 * check still finds it by that name.
	 *
	 * @see TRG_Base.bypassAction
	 * @see TRG_Base.isRegisteredActionBypassed
	 */
	@IsTest
	private static void shouldKeepUnregisteredActionClassNameAsGiven()
	{
		Test.startTest();
		TRG_Base.bypassAction(UNREGISTERED_ACTION_CLASS_NAME);
		Test.stopTest();

		Assert.isTrue(TRG_Base.isRegisteredActionBypassed(UNREGISTERED_ACTION_CLASS_NAME.toLowerCase()),
				'Expected a name that matches no trigger action to be kept as given');
	}

	/**
	 * @description Tests that the trigger dispatcher check and the public check both say no when nothing is bypassed.
	 *
	 * @see TRG_Base.isActionBypassed
	 * @see TRG_Base.isRegisteredActionBypassed
	 */
	@IsTest
	private static void shouldReportNoActionBypassedWhenNoneIsSet()
	{
		Test.startTest();
		Boolean isBypassed = TRG_Base.isActionBypassed(PACKAGED_ACTION_BARE_CLASS_NAME);
		Boolean isRegisteredBypassed = TRG_Base.isRegisteredActionBypassed(TRG_AsyncChainRunTransition.class.getName());
		Test.stopTest();

		Assert.isFalse(isBypassed, 'Expected no action to be bypassed when no bypass was set');
		Assert.isFalse(isRegisteredBypassed, 'Expected the trigger dispatcher check to find no bypass when none was set');
	}

	/**
	 * @description Tests that a blank action name is stored and found as it is, without any name lookup.
	 *
	 * @see TRG_Base.bypassAction
	 * @see TRG_Base.isActionBypassed
	 */
	@IsTest
	private static void shouldKeepBlankActionClassNameAsGiven()
	{
		Test.startTest();
		TRG_Base.bypassAction(UTIL_String.EMPTY);
		Test.stopTest();

		Assert.isTrue(TRG_Base.isActionBypassed(UTIL_String.EMPTY), 'Expected a blank action name to be stored and found as it is');
		Assert.isFalse(TRG_Base.isActionBypassed(PACKAGED_ACTION_BARE_CLASS_NAME), 'Expected a blank bypass not to cover a real action');
	}

	/**
	 * @description Tests that `TRG_Base.clearActionBypass(String)` flags the audit entry when the
	 * cleared target matches no registered `TriggerAction__mdt` row, mirroring the bypass leg.
	 *
	 * @see TRG_Base.clearActionBypass
	 * @see SEL_TriggerAction.isRegisteredActionClassName
	 */
	@IsTest
	private static void shouldAnnotateActionClearAuditWhenTargetMatchesNoRegisteredAction()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();
		TriggerAction__mdt registered = (TriggerAction__mdt)TST_Builder.of(TriggerAction__mdt.SObjectType)
				.withOverride(TriggerAction__mdt.ApexClassName__c, 'TRG_SetFoobarDefaults')
				.withoutInsertion()
				.build();
		QRY_Builder.setMock(TriggerAction__mdt.SObjectType, new List<TriggerAction__mdt> {registered});

		Test.startTest();
		TRG_Base.clearActionBypass('TRG_NoSuchActionAnywhere');
		Test.stopTest();

		Map<String, Object> context = findTriggerAuditContextWithAction('TRG_NoSuchActionAnywhere', UTIL_BypassAudit.SURFACE_TRIGGER_ACTION, UTIL_BypassAudit.ACTION_CLEAR);
		Assert.isNotNull(context, 'clearActionBypass should emit a trigger-action CLEAR audit entry');
		Assert.areEqual('true', String.valueOf(context.get(UTIL_BypassAudit.CONTEXT_UNMATCHED_TARGET)),
				'A clear whose target matches no registered TriggerAction__mdt row should carry the unmatched flag');
	}

	/**
	 * @description Tests that `TRG_Base.clearAllActionBypasses()` never carries the unmatched
	 * flag: the `ALL` target is not a class name and the registration lookup must be skipped.
	 *
	 * @see TRG_Base.clearAllActionBypasses
	 */
	@IsTest
	private static void shouldNotAnnotateClearAllActionBypassesAudit()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		Test.startTest();
		TRG_Base.clearAllActionBypasses();
		Test.stopTest();

		Map<String, Object> context = findTriggerAuditContextWithAction(UTIL_BypassAudit.TARGET_ALL, UTIL_BypassAudit.SURFACE_TRIGGER_ACTION, UTIL_BypassAudit.ACTION_CLEAR_ALL);
		Assert.isNotNull(context, 'clearAllActionBypasses should emit a trigger-action CLEAR_ALL audit entry');
		Assert.isNull(context.get(UTIL_BypassAudit.CONTEXT_UNMATCHED_TARGET),
				'The clear-all audit entry should never carry the unmatched flag');
	}

	/**
	 * @description Tests that `TRG_Base.clearBypass(SObjectType)` emits a `trigger-object` audit
	 * entry with the `CLEAR` action. Closes the CAP-055 documented edge case for the per-object
	 * bypass-clear surface.
	 *
	 * @see TRG_Base.clearBypass
	 * @see UTIL_BypassAudit.emit
	 */
	@IsTest
	private static void shouldEmitClearBypassAuditOnTriggerObjectClear()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		TRG_Base.bypass(Foobar__c.SObjectType);

		Test.startTest();
		TRG_Base.clearBypass(Foobar__c.SObjectType);
		Test.stopTest();

		Map<String, Object> bypassContext = findTriggerAuditContextWithAction(SEL_Foobar.OBJECT_NAME, UTIL_BypassAudit.SURFACE_TRIGGER_OBJECT, UTIL_BypassAudit.ACTION_BYPASS);
		Assert.isNotNull(bypassContext, 'setup phase bypass should have emitted a trigger-object BYPASS audit entry');
		Map<String, Object> clearContext = findTriggerAuditContextWithAction(SEL_Foobar.OBJECT_NAME, UTIL_BypassAudit.SURFACE_TRIGGER_OBJECT, UTIL_BypassAudit.ACTION_CLEAR);
		Assert.isNotNull(clearContext, 'clearBypass should emit a trigger-object CLEAR audit entry');
	}

	/**
	 * @description Tests that `TRG_Base.clearAllBypasses()` emits a `trigger-object` audit
	 * entry with the `CLEAR_ALL` action and `ALL` target. Closes the CAP-055 documented edge
	 * case for the bulk-clear surface.
	 *
	 * @see TRG_Base.clearAllBypasses
	 * @see UTIL_BypassAudit.emit
	 */
	@IsTest
	private static void shouldEmitClearAllBypassAudit()
	{
		LOG_Builder.ignoreTestMode = true;
		TST_Factory.setupLoggerForTest();

		TRG_Base.bypass(Foobar__c.SObjectType);

		Test.startTest();
		TRG_Base.clearAllBypasses();
		Test.stopTest();

		Map<String, Object> bypassContext = findTriggerAuditContextWithAction(SEL_Foobar.OBJECT_NAME, UTIL_BypassAudit.SURFACE_TRIGGER_OBJECT, UTIL_BypassAudit.ACTION_BYPASS);
		Assert.isNotNull(bypassContext, 'setup phase bypass should have emitted a trigger-object BYPASS audit entry');
		Map<String, Object> clearAllContext =
				findTriggerAuditContextWithAction(UTIL_BypassAudit.TARGET_ALL, UTIL_BypassAudit.SURFACE_TRIGGER_OBJECT, UTIL_BypassAudit.ACTION_CLEAR_ALL);
		Assert.isNotNull(clearAllContext, 'clearAllBypasses should emit a trigger-object CLEAR_ALL audit entry');
	}

	/**
	 * @description Locates the most-recent bypass audit entry whose `target` and `surface` match
	 * the supplied values. Filtering by both keeps assertions stable when other framework-internal
	 * audits also fire during the test setup phase.
	 *
	 * @param target The bypass audit `target` context value to find.
	 * @param surface The bypass audit `surface` context value to match.
	 *
	 * @return The inner context map for the matching audit entry, or `null` if none exists.
	 */
	private static Map<String, Object> findTriggerAuditContext(String target, String surface)
	{
		for(LogEntry__c entry : new SEL_LogEntry().findAllOrderedByCreatedDateDesc())
		{
			Map<String, Object> context = SEL_LogEntry.parseContextDataForTest(entry);
			if(context != null && target.equals(context.get(UTIL_BypassAudit.CONTEXT_TARGET)) && surface.equals(context.get(UTIL_BypassAudit.CONTEXT_SURFACE)))
			{
				return context;
			}
		}
		return null;
	}

	/**
	 * @description Locates the most-recent bypass audit entry whose `target`, `surface`, and
	 * `action` all match the supplied values. Used for tests that need to disambiguate between
	 * setup-phase BYPASS calls and the assert-phase CLEAR / CLEAR_ALL emissions for the same target.
	 *
	 * @param target The bypass audit `target` context value to find.
	 * @param surface The bypass audit `surface` context value to match.
	 * @param action The bypass audit `action` context value to match.
	 *
	 * @return The inner context map for the matching audit entry, or `null` if none exists.
	 */
	private static Map<String, Object> findTriggerAuditContextWithAction(String target, String surface, String action)
	{
		for(LogEntry__c entry : new SEL_LogEntry().findAllOrderedByCreatedDateDesc())
		{
			Map<String, Object> context = SEL_LogEntry.parseContextDataForTest(entry);
			if(context != null
					&& target.equals(context.get(UTIL_BypassAudit.CONTEXT_TARGET))
					&& surface.equals(context.get(UTIL_BypassAudit.CONTEXT_SURFACE))
					&& action.equals(context.get(UTIL_BypassAudit.CONTEXT_ACTION)))
			{
				return context;
			}
		}
		return null;
	}
}