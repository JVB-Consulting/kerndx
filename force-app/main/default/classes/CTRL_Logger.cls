// SPDX-License-Identifier: Apache-2.0
/**
 * @description Controller for receiving and persisting logs from LWC components.
 * Supports correlation IDs to link LWC logs with server-side operations.
 *
 * @see CTRL_Logger_TEST
 *
 * @author Jason van Beukering
 *
 * @group Logging
 *
 * @date December 2025, December 2026
 *
 * @example
 * ```javascript
 * // From JavaScript (LWC)
 * import persistLogs from '@salesforce/apex/CTRL_Logger.persistLogs';
 * const logs = [
 *     {
 *         timestamp: new Date(), level: 'INFO', message: 'User clicked save', correlationId: 'abc-123',
 *         context: JSON.stringify({componentName: 'orderPanel', actionName: 'submitOrder'})
 *     }
 * ];
 * await persistLogs({entries: logs});
 * ```
 */
public inherited sharing class CTRL_Logger
{
	/**
	 * @description Context key naming the LWC bundle a client entry came from, such as `orderPanel`.
	 */
	@TestVisible
	private static final String CONTEXT_COMPONENT_NAME = 'componentName';

	/**
	 * @description Stand-in used in the class/method label when a client entry names neither a
	 * component nor an action.
	 */
	@TestVisible
	private static final String UNKNOWN_SOURCE = 'unknown';

	/**
	 * @description Context keys whose values name where a client entry came from, in the order they
	 * read in the class/method label: the component first, then the action it was performing.
	 */
	private static final List<String> SOURCE_CONTEXT_KEYS = new List<String> {CONTEXT_COMPONENT_NAME, LOG_Engine.CONTEXT_ACTION_NAME};

	/**
	 * @description The most log entries one call writes. The browser sends its entries as one text. The method reads
	 * them one at a time and stops after this many, so a call that sends more cannot make the method use more memory.
	 */
	@TestVisible
	private static final Integer MAXIMUM_ENTRY_COUNT = 100;

	/**
	 * @description The longest text, in characters, that one call reads. A longer text is not read at all.
	 */
	@TestVisible
	private static final Integer MAXIMUM_TEXT_LENGTH = 500000;

	/**
	 * @description The fingerprint of the warning written when a call sends more entries than MAXIMUM_ENTRY_COUNT. A
	 * fingerprint is a fixed key that groups repeats of the same event: the log stores the first warning in full and
	 * then only counts the repeats.
	 */
	@TestVisible
	private static final String TOO_MANY_ENTRIES_FINGERPRINT = 'component-log-too-many-entries';

	/**
	 * @description The fingerprint of the warning written when a call sends a text longer than MAXIMUM_TEXT_LENGTH.
	 */
	@TestVisible
	private static final String TEXT_TOO_LONG_FINGERPRINT = 'component-log-text-too-long';

	/**
	 * @description The class/method label of the two warnings. It names this method, because the warnings come from it
	 * and not from a component.
	 */
	private static final String ENDPOINT_LOCATION = CTRL_Logger.class.getName() + UTIL_String.DOT + 'persistLogs';

	/**
	 * @description The text of the warning written when a call sends too many entries. The placeholder is the most
	 * entries one call writes. It is a message for developers in the log, so it is not a Custom Label.
	 */
	private static final String TOO_MANY_ENTRIES_MESSAGE = 'A component sent more than {0} log entries in one call. Only the first {0} entries were read. '
			+ 'The rest were not read and not written.';

	/**
	 * @description The text of the warning written when a call sends a text that is too long. The placeholder is the
	 * longest text one call reads. It is a message for developers in the log, so it is not a Custom Label.
	 */
	private static final String TEXT_TOO_LONG_MESSAGE = 'A component sent log entries in a text longer than {0} characters. '
			+ 'None of the entries were read or written.';

	/**
	 * @description The text of the error thrown when a call sends valid JSON that is not a list of entries. It is a
	 * message for developers, so it is not a Custom Label.
	 */
	private static final String TEXT_NOT_A_LIST_MESSAGE = 'The log entries must be sent as a JSON list.';

	/**
	 * @description Persists LWC logs to the logging framework. Accepts a JSON string because LWC
	 * does not support inner class or Map deserialization for @AuraEnabled parameters. Each
	 * entry's client context is persisted into `ContextData__c`, a client JavaScript error
	 * stack, when present, becomes the entry's stack trace, the exception class the client
	 * reported becomes the entry's exception type, and the component and action named in that
	 * context become the entry's class/method label. The operation context this opens for the batch is
	 * closed again whether the batch is written or an entry in it cannot be read, so a failure here never
	 * leaves a later log entry in the same request stamped with it.
	 *
	 * The method has two limits, because anyone who may use the component can call it:
	 * - A text longer than MAXIMUM_TEXT_LENGTH is not read. One warning entry says so.
	 * - The entries are read one at a time, and reading stops after MAXIMUM_ENTRY_COUNT entries. Those entries are
	 * written, and one warning entry says that more came. The entries after the limit are not read, so they are not
	 * counted either.
	 *
	 * In both cases the call ends without an error. Each warning has a fingerprint, so repeats from many calls are
	 * stored once with a count. A warning entry follows the org's log level settings like any other warning, so an org
	 * that turned warnings off does not get it.
	 *
	 * If an entry before the limit has a context that is not valid JSON, the call fails on that entry, and the
	 * too-many-entries warning is still written.
	 *
	 * A text that is valid JSON but not a list of entries throws a JSONException.
	 *
	 * @param entriesJson JSON-serialized List of DTO_ClientLogEntry objects to persist.
	 */
	@AuraEnabled
	public static void persistLogs(String entriesJson)
	{
		if((entriesJson?.length() ?? 0) > MAXIMUM_TEXT_LENGTH)
		{
			emitLimitWarning(TEXT_TOO_LONG_FINGERPRINT, TEXT_TOO_LONG_MESSAGE, MAXIMUM_TEXT_LENGTH);
			return;
		}

		if(String.isBlank(entriesJson))
		{
			return;
		}

		JSONParser parser = JSON.createParser(entriesJson);
		List<DTO_ClientLogEntry> dtoClientLogEntries = readEntries(parser);
		Boolean hasEntriesLeftOut = dtoClientLogEntries.size() == MAXIMUM_ENTRY_COUNT && hasAnotherEntry(parser);

		try
		{
			writeEntries(dtoClientLogEntries);
		}
		finally
		{
			if(hasEntriesLeftOut)
			{
				emitLimitWarning(TOO_MANY_ENTRIES_FINGERPRINT, TOO_MANY_ENTRIES_MESSAGE, MAXIMUM_ENTRY_COUNT);
			}
		}
	}

	/**
	 * @description Reads the entries from the start of the text, one at a time, and stops after MAXIMUM_ENTRY_COUNT
	 * entries. Only the entries it returns are turned into objects, so the memory it uses does not grow with the number
	 * of entries in the text. A text that is the JSON value null gives no entries. A text that is some other JSON
	 * value, for example an object, throws a JSONException.
	 *
	 * @param parser The reader of the text the browser sent, not yet moved.
	 *
	 * @return The entries read, at most MAXIMUM_ENTRY_COUNT of them.
	 */
	private static List<DTO_ClientLogEntry> readEntries(JSONParser parser)
	{
		List<DTO_ClientLogEntry> dtoClientLogEntries = new List<DTO_ClientLogEntry>();
		JSONToken firstToken = parser.nextToken();

		if(firstToken != JSONToken.START_ARRAY && firstToken != JSONToken.VALUE_NULL)
		{
			throw new JSONException(TEXT_NOT_A_LIST_MESSAGE);
		}

		if(firstToken == JSONToken.START_ARRAY)
		{
			while(dtoClientLogEntries.size() < MAXIMUM_ENTRY_COUNT && hasAnotherEntry(parser))
			{
				dtoClientLogEntries.add((DTO_ClientLogEntry)parser.readValueAs(DTO_ClientLogEntry.class));
			}
		}

		return dtoClientLogEntries;
	}

	/**
	 * @description Moves the reader one step and checks whether that step starts another entry of the list, rather than
	 * the end of the list or the end of the text.
	 *
	 * @param parser The reader of the text, placed just before the next entry or the end of the list.
	 *
	 * @return True when another entry follows.
	 */
	private static Boolean hasAnotherEntry(JSONParser parser)
	{
		JSONToken token = parser.nextToken();
		return token != null && token != JSONToken.END_ARRAY;
	}

	/**
	 * @description Writes one warning entry about a call that went over a limit, at this method's own location. The
	 * fingerprint makes repeats of the same warning stored once, with a count.
	 *
	 * @param fingerprintKey The fixed key that names the kind of warning.
	 * @param message The warning text, with one placeholder for the limit.
	 * @param limitValue The limit the call went over.
	 */
	private static void emitLimitWarning(String fingerprintKey, String message, Integer limitValue)
	{
		LOG_Builder.build().at(ENDPOINT_LOCATION).warn(String.format(message, new List<Object> {limitValue})).withFingerprintInternal(fingerprintKey).emit();
	}

	/**
	 * @description Writes the entries read from one call. It uses the correlation ID of the first entry for the whole
	 * call; that ID links the browser's entries to the server's. While it writes, it marks each entry as coming from a
	 * Lightning web component. It removes that mark when it is done, also when an entry cannot be read.
	 *
	 * @param dtoClientLogEntries The entries to write; nothing is written when the list is empty.
	 */
	private static void writeEntries(List<DTO_ClientLogEntry> dtoClientLogEntries)
	{
		if(!dtoClientLogEntries.isEmpty())
		{
			// Use the correlation ID from the first log dtoClientLogEntry
			String clientCorrelationId = dtoClientLogEntries.iterator().next().correlationId;
			if(String.isNotBlank(clientCorrelationId))
			{
				LOG_Engine.setCorrelationId(clientCorrelationId);
			}

			// Push LWC context
			LOG_Engine.pushOperationContext(LOG_Engine.OperationType.LWC, new Map<String, String> {LOG_Engine.CONTEXT_SOURCE => LOG_Engine.OperationType.LWC.name()});

			try
			{
				for(DTO_ClientLogEntry dtoClientLogEntry : dtoClientLogEntries)
				{
					Map<String, Object> contextMap = String.isNotBlank(dtoClientLogEntry.context)
							? (Map<String, Object>)JSON.deserializeUntyped(dtoClientLogEntry.context)
							: null;
					Map<String, String> sourceNames = resolveSourceNames(contextMap);
					LOG_Builder.LogEntry entry = LOG_Builder.build().at(buildClassMethod(sourceNames));

					attachClientContext(entry, contextMap, sourceNames.keySet());

					switch on dtoClientLogEntry.level
					{
						when ERROR
						{
							entry.error(dtoClientLogEntry.message).emit();
						}
						when WARN
						{
							entry.warn(dtoClientLogEntry.message).emit();
						}
						when DEBUG
						{
							entry.debug(dtoClientLogEntry.message).emit();
						}
						when else
						{
							entry.info(dtoClientLogEntry.message).emit();
						}
					}
				}
			}
			finally
			{
				LOG_Engine.popOperationContext();
			}
		}
	}

	/**
	 * @description Collects the client context values that name where an entry came from — the
	 * component and the action — keyed by their context key. Only non-blank text can name either,
	 * so anything else (an absent key, a number, a nested object) is left out and stays in the
	 * persisted context rather than being promoted.
	 *
	 * @param contextMap The deserialized client context, or null when the client sent none.
	 *
	 * @return The usable source names keyed by context key; empty when the entry named nothing.
	 */
	private static Map<String, String> resolveSourceNames(Map<String, Object> contextMap)
	{
		Map<String, String> sourceNames = new Map<String, String>();

		for(String key : SOURCE_CONTEXT_KEYS)
		{
			Object value = contextMap?.get(key);

			if(value instanceof String && String.isNotBlank((String)value))
			{
				sourceNames.put(key, (String)value);
			}
		}

		return sourceNames;
	}

	/**
	 * @description Builds the class/method label for a client entry: the LWC operation type, then
	 * the component and the action the client named, joined as `LWC/orderPanel.submitOrder`. An
	 * entry that named only one of the two carries just that one; an entry that named neither falls
	 * back to `LWC/unknown`.
	 *
	 * @param sourceNames The usable source names keyed by context key, from `resolveSourceNames`.
	 *
	 * @return The class/method label to stamp on the entry.
	 */
	private static String buildClassMethod(Map<String, String> sourceNames)
	{
		List<String> sourceSegments = new List<String>();

		for(String key : SOURCE_CONTEXT_KEYS)
		{
			if(sourceNames.containsKey(key))
			{
				sourceSegments.add(sourceNames.get(key));
			}
		}

		return LOG_Engine.COMPONENT_SOURCE_PREFIX + (sourceSegments.isEmpty() ? UNKNOWN_SOURCE : String.join(sourceSegments, '.'));
	}

	/**
	 * @description Carries the client-supplied context payload onto the log entry so it persists
	 * into `ContextData__c`, and promotes two of its values into fields of their own: the
	 * client-side JavaScript error stack into the entry's stack trace (the synthetic Apex trace for
	 * an LWC entry holds only framework plumbing), and the exception class the client reported into
	 * the entry's exception type, which is what problem grouping keys on. A key is left out of the
	 * persisted context only when its value was actually promoted elsewhere on the entry — the
	 * component name and action name into the classMethod label, the error stack into
	 * `StackTrace__c`, the exception class into `ExceptionType__c`. A value that could not be
	 * promoted (non-text or blank) stays in context so no client data is lost.
	 *
	 * @param entry The builder entry being assembled for one client log line.
	 * @param contextMap The deserialized client context, or null when the client sent none.
	 * @param labelledKeys The context keys already promoted into the classMethod label.
	 */
	private static void attachClientContext(LOG_Builder.LogEntry entry, Map<String, Object> contextMap, Set<String> labelledKeys)
	{
		if(contextMap == null || contextMap.isEmpty())
		{
			return;
		}

		Object clientStackTrace = contextMap.get(LOG_Engine.CONTEXT_ERROR_STACK);
		Object clientExceptionType = contextMap.get(LOG_Engine.CONTEXT_EXCEPTION_TYPE);
		Set<String> promotedKeys = new Set<String>(labelledKeys);

		if(clientStackTrace instanceof String && String.isNotBlank((String)clientStackTrace))
		{
			entry.withStackTraceInternal((String)clientStackTrace);
			promotedKeys.add(LOG_Engine.CONTEXT_ERROR_STACK);
		}

		if(clientExceptionType instanceof String && String.isNotBlank((String)clientExceptionType))
		{
			entry.withExceptionTypeInternal((String)clientExceptionType);
			promotedKeys.add(LOG_Engine.CONTEXT_EXCEPTION_TYPE);
		}

		for(String key : contextMap.keySet())
		{
			if(!promotedKeys.contains(key))
			{
				entry.withContext(key, contextMap.get(key));
			}
		}
	}

	/**
	 * @description DTO class representing a client-side log entry from LWC.
	 * Properties are AuraEnabled to allow direct passing from JavaScript.
	 */
	public class DTO_ClientLogEntry
	{
		/**
		 * @description Timestamp of when the log was created
		 */
		@AuraEnabled
		public Datetime timestamp;
		/**
		 * @description Log level (DEBUG, INFO, WARN, ERROR)
		 */
		@AuraEnabled
		public LoggingLevel level;
		/**
		 * @description The text the component logged. persistLogs passes it unchanged to the log builder at the entry's level,
		 * and any level other than ERROR, WARN or DEBUG is logged as INFO.
		 */
		@AuraEnabled
		public String message;
		/**
		 * @description Correlation ID for linking related logs
		 */
		@AuraEnabled
		public String correlationId;
		/**
		 * @description Additional context data as a JSON string.
		 */
		@AuraEnabled
		public String context;
	}
}