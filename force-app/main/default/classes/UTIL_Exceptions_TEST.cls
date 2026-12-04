// SPDX-License-Identifier: Apache-2.0
/**
 * @description Validates instantiation and message propagation for each UTIL_Exceptions exception type.
 *
 * @see UTIL_Exceptions
 *
 * @author Jason van Beukering
 *
 * @group Utilities
 *
 * @date February 2026, November 2026
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest(seeAllData=false isParallel=true)
private class UTIL_Exceptions_TEST
{
	/**
	 * @description Shared error text for all throw-and-catch assertions.
	 */
	private static final String ERROR_MESSAGE = 'Simulated failure for unit test';

	/**
	 * @description Length of the random text used for each item that was not started.
	 */
	private static final Integer UNSENT_ITEM_LENGTH = 8;

	/**
	 * @description Verifies ConfigurationException carries the supplied message.
	 */
	@IsTest
	private static void shouldThrowConfigurationException()
	{
		try
		{
			throw new UTIL_Exceptions.ConfigurationException(ERROR_MESSAGE);
		}
		catch(Exception caught)
		{
			Assert.isInstanceOfType(caught, UTIL_Exceptions.ConfigurationException.class, 'Expected ConfigurationException');
			Assert.areEqual(ERROR_MESSAGE, caught.getMessage(), 'Message should match');
		}
	}

	/**
	 * @description Verifies NotFoundException carries the supplied message.
	 */
	@IsTest
	private static void shouldThrowNotFoundException()
	{
		try
		{
			throw new UTIL_Exceptions.NotFoundException(ERROR_MESSAGE);
		}
		catch(Exception caught)
		{
			Assert.isInstanceOfType(caught, UTIL_Exceptions.NotFoundException.class, 'Expected NotFoundException');
			Assert.areEqual(ERROR_MESSAGE, caught.getMessage(), 'Message should match');
		}
	}

	/**
	 * @description Verifies IllegalStateException carries the supplied message.
	 */
	@IsTest
	private static void shouldThrowIllegalStateException()
	{
		try
		{
			throw new UTIL_Exceptions.IllegalStateException(ERROR_MESSAGE);
		}
		catch(Exception caught)
		{
			Assert.isInstanceOfType(caught, UTIL_Exceptions.IllegalStateException.class, 'Expected IllegalStateException');
			Assert.areEqual(ERROR_MESSAGE, caught.getMessage(), 'Message should match');
		}
	}

	/**
	 * @description Verifies MaskingBlockedException carries the supplied message and is
	 * catchable by its global type from the kern namespace.
	 */
	@IsTest
	private static void shouldThrowMaskingBlockedException()
	{
		try
		{
			throw new UTIL_Exceptions.MaskingBlockedException(ERROR_MESSAGE);
		}
		catch(Exception caught)
		{
			Assert.isInstanceOfType(caught, UTIL_Exceptions.MaskingBlockedException.class, 'Expected MaskingBlockedException');
			Assert.areEqual(ERROR_MESSAGE, caught.getMessage(), 'Message should match');
		}
	}

	/**
	 * @description Verifies that an ordinary runtime exception is not read as a fatal governor error, so a caller's
	 * catch block handles it through its own failure policy instead of rethrowing it.
	 */
	@IsTest
	private static void shouldNotReadAnOrdinaryExceptionAsAFatalGovernorError()
	{
		Boolean isFatal = UTIL_Exceptions.isFatalGovernorError(new UTIL_Exceptions.IllegalStateException(ERROR_MESSAGE));

		Assert.isFalse(isFatal, 'Expected an IllegalStateException not to be read as a fatal governor error, got a fatal reading');
	}

	/**
	 * @description Verifies PermanentFailureException carries the supplied message and is catchable by its own type, which
	 * is how the outbound retry decision recognises a handler's refusal of a retry.
	 */
	@IsTest
	private static void shouldThrowPermanentFailureException()
	{
		try
		{
			throw new UTIL_Exceptions.PermanentFailureException(ERROR_MESSAGE);
		}
		catch(Exception caught)
		{
			Assert.isInstanceOfType(caught, UTIL_Exceptions.PermanentFailureException.class, 'Expected PermanentFailureException, got ' + caught.getTypeName());
			Assert.areEqual(ERROR_MESSAGE, caught.getMessage(), 'Expected the supplied message, got ' + caught.getMessage());
		}
	}

	/**
	 * @description Verifies RequestRefusedException is a PermanentFailureException that carries the supplied message, so the
	 * outbound retry decision refuses it as it refuses its parent.
	 */
	@IsTest
	private static void shouldThrowRequestRefusedExceptionAsAPermanentFailure()
	{
		try
		{
			refuseTheRequest();
			Assert.fail('Expected RequestRefusedException to be thrown');
		}
		catch(UTIL_Exceptions.PermanentFailureException caught)
		{
			Assert.isInstanceOfType(caught, UTIL_Exceptions.RequestRefusedException.class, 'Expected RequestRefusedException, got ' + caught.getTypeName());
			Assert.areEqual(ERROR_MESSAGE, caught.getMessage(), 'Expected the supplied message, got ' + caught.getMessage());
		}
	}

	/**
	 * @description Verifies LaunchRefusedException keeps the exception that caused it, takes its message from that
	 * exception, and keeps the items that were not started.
	 */
	@IsTest
	private static void shouldKeepTheCauseAndTheUnsentItems()
	{
		UTIL_Exceptions.IllegalStateException cause = new UTIL_Exceptions.IllegalStateException(ERROR_MESSAGE);
		List<Object> unsentItems = new List<Object> {UTIL_Random.randomAlphanumeric(UNSENT_ITEM_LENGTH), UTIL_Random.randomAlphanumeric(UNSENT_ITEM_LENGTH)};

		UTIL_Exceptions.LaunchRefusedException refused = new UTIL_Exceptions.LaunchRefusedException(cause, unsentItems);

		Assert.areEqual(cause, refused.getCause(), 'Expected the exception to keep its cause, got ' + refused.getCause());
		Assert.areEqual(ERROR_MESSAGE, refused.getMessage(), 'Expected the message of the cause, got ' + refused.getMessage());
		Assert.areEqual(unsentItems, refused.unsentItems, 'Expected the items that were not started, got ' + refused.unsentItems);
	}

	/**
	 * @description Verifies a HiddenValueException built with each reason keeps that reason and its message.
	 */
	@IsTest
	private static void shouldKeepTheReasonItWasBuiltWith()
	{
		for(UTIL_Exceptions.HiddenValueReason reason : UTIL_Exceptions.HiddenValueReason.values())
		{
			UTIL_Exceptions.HiddenValueException refused = new UTIL_Exceptions.HiddenValueException(ERROR_MESSAGE, reason);

			Assert.areEqual(reason, refused.reason, 'Expected the reason it was built with, got ' + refused.reason);
			Assert.areEqual(ERROR_MESSAGE, refused.getMessage(), 'Expected the supplied message, got ' + refused.getMessage());
		}
	}

	/**
	 * @description Verifies a HiddenValueException built with only a message says that a masking rule hid the value.
	 */
	@IsTest
	private static void shouldSayMaskedWhenBuiltWithOnlyAMessage()
	{
		UTIL_Exceptions.HiddenValueException refused = new UTIL_Exceptions.HiddenValueException(ERROR_MESSAGE);

		Assert.areEqual(UTIL_Exceptions.HiddenValueReason.MASKED, refused.reason, 'Expected MASKED, got ' + refused.reason);
		Assert.areEqual(ERROR_MESSAGE, refused.getMessage(), 'Expected the supplied message, got ' + refused.getMessage());
	}

	/**
	 * @description Throws a RequestRefusedException with the shared test message.
	 */
	private static void refuseTheRequest()
	{
		throw new UTIL_Exceptions.RequestRefusedException(ERROR_MESSAGE);
	}
}