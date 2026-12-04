// SPDX-License-Identifier: Apache-2.0
/**
 * @description Internal processor for asynchronous execution, automatically switching between Queueable and Batchable contexts.
 * This class is a self-contained engine that processes data based on logic provided via the Processable interface.
 *
 * Logic that also implements IF_Async.Recoverable can hand back items a job did not run, and can name the items of a
 * failed job that may run again. See IF_Async.Recoverable for what this engine does with them.
 *
 * This class should not be instantiated directly. Use UTIL_AsynchronousJobLauncher.process() as the
 * public entry point for all asynchronous processing needs. The launcher handles delayed execution,
 * request configuration, and proper processor instantiation.
 *
 * @see UTIL_AsynchronousJobLauncher
 * @see IF_Async
 * @see UTIL_StatefulAsynchronousBatch
 * @see UTIL_AsynchronousJobLauncher_TEST
 *
 * @author Jason van Beukering
 *
 * @group Async Processing
 *
 * @date September 2025, November 2026
 */
@SuppressWarnings('PMD.CognitiveComplexity,PMD.CyclomaticComplexity,PMD.ExcessiveClassLength')
public without sharing class UTIL_AdaptiveAsynchronousProcessor implements
				Database.AllowsCallouts,
				Database.Batchable<Object>,
				Database.RaisesPlatformEvents,
				INT_Process
{

	/**
	 * @description Set this value to true in an unit test to ensure we test that events are processed via batch
	 * to simulate scenarios where query governor limits will be breached
	 */
	@TestVisible
	private static Boolean simulateQueryLimits = false;

	/**
	 * @description Flag to simulate Queueable limits for testing purposes. It means two things. When the engine picks a
	 * strategy for AUTO, it counts as one free job slot. When a batch step wants to queue a job for the items handed
	 * back, it counts as no free job slot.
	 */
	@TestVisible
	private static Boolean simulateQueueableLimits = false;

	/**
	 * @description The scope sizes at which the platform's retrieve chunk changes: a scope up to the first value reads
	 * chunks of that size, up to the second reads chunks of the second, and anything above reads chunks of the last.
	 */
	private static final List<Integer> RETRIEVE_CHUNK_SIZES = new List<Integer> {100, 400, 2000};

	/**
	 * @description Every scope size that divides its retrieve chunk exactly, in ascending order: the divisors of 100 for
	 * a chunk of 100, then the sizes above 100 that divide a chunk of 400 or 2,000.
	 */
	private static final List<Integer> FITTING_SCOPE_SIZES = new List<Integer> {1, 2, 4, 5, 10, 20, 25, 50, 100, 200, 400, 500, 1000, 2000};

	/**
	 * @description Context key naming the retrieve chunk a batch reads at its scope size.
	 */
	private static final String CONTEXT_RETRIEVE_CHUNK = 'retrieveChunk';

	/**
	 * @description Context key naming the scope size a batch was launched with.
	 */
	private static final String CONTEXT_SCOPE_SIZE = 'scopeSize';

	/**
	 * @description Context key listing the scope sizes nearest to the launched one that fit their chunk.
	 */
	private static final String CONTEXT_FITTING_SCOPE_SIZES = 'fittingScopeSizes';

	/**
	 * @description Fingerprint prefix of the scope-size warning, so a job launched many times with the same size folds
	 * into one problem in the Log Console instead of one row per launch.
	 */
	private static final String FINGERPRINT_SCOPE_SIZE = 'batch-scope-size-does-not-fit:';

	/**
	 * @description Text of the scope-size warning: the size, the chunk of records the platform reads, the short run each
	 * chunk leaves, and the sizes that fit.
	 */
	private static final String MESSAGE_SCOPE_SIZE_FORMAT =
			'Batch size {0} does not divide the chunk of {1} records the platform reads: every chunk ends with a short run of {2} records, ' +
			'so the job makes more execute() calls than it needs. Sizes that fit: {3}.';

	/**
	 * @description Where the processor writes its error from when a batch step cannot queue the job for the items the
	 * processing logic handed back.
	 */
	private static final String LOCATION_QUEUE_ITEMS_HANDED_BACK = '/queueItemsHandedBack';

	/**
	 * @description Text of the error written when a batch step has no free job slot for the items handed back.
	 */
	private static final String MESSAGE_NO_JOB_SLOT_FOR_ITEMS_HANDED_BACK =
			'The batch step has no free job slot, so the items the processing logic handed back were not queued. They are listed in this entry.';

	/**
	 * @description Where the processor writes its error from when the processing logic throws an exception while it
	 * says which items a job did not run.
	 */
	private static final String LOCATION_GET_ITEMS_NOT_RUN = '/getItemsNotRun';

	/**
	 * @description Where the processor writes its error from when the processing logic throws an exception while it
	 * names the items of a failed job that may run again.
	 */
	private static final String LOCATION_GET_ITEMS_TO_RUN_AGAIN = '/getItemsToRunAgain';

	/**
	 * @description Where the processor writes its error from when a job hands back every item it was given.
	 */
	private static final String LOCATION_DROP_ITEMS_WHEN_NONE_RAN = '/dropItemsWhenNoneRan';

	/**
	 * @description Text of the error written when a job hands back every item it was given. The value in braces is the
	 * class name of the processing logic.
	 */
	private static final String MESSAGE_NO_ITEM_RAN_FORMAT =
			'The job of {0} handed back every item it was given, so no item ran. The items are not queued again, so that the run ends. ' +
			'They are listed in this entry.';

	/**
	 * @description Stores the user's processing logic
	 */
	private IF_Async.Processable processorLogic;

	/**
	 * @description The queryable defining the query criteria for retrieving records.
	 */
	private IF_Queryable queryable;

	/**
	 * @description The Queueable wrapper instance for handling Queueable execution.
	 * Initialized when Queueable processing is selected.
	 */
	@TestVisible
	private AsyncProcessorQueueable queueable;

	/**
	 * @description Configuration object holding performance settings for the processor.
	 * Defaults to a new `DTO_ProcessSettings` instance with platform limit defaults.
	 */
	@TestVisible
	private DTO_ProcessSettings processSettings = new DTO_ProcessSettings();

	/**
	 * @description List of objects to be processed, accessible by subclasses in `innerExecute`.
	 * Populated automatically based on the query or list provided to `initialise`.
	 */
	private List<Object> itemsToProcess
	{
		get
		{
			if(itemsToProcess == null)
			{
				itemsToProcess = new List<Object>();
			}
			return itemsToProcess;
		}
		set;
	}

	/**
	 * @description The items of a chain that wait for later jobs while the current job runs. They are kept on the
	 * processor, which Salesforce saves with the job, so the finalizer still knows them when the job fails.
	 *
	 * A job saved before this value existed has no value for it, so the value is read as an empty list when it is not
	 * set. The same holds for itemsToRunAloneCount and isFinishStepRunByBatch.
	 */
	private List<Object> waitingItems
	{
		get
		{
			if(waitingItems == null)
			{
				waitingItems = new List<Object>();
			}
			return waitingItems;
		}
		set;
	}

	/**
	 * @description How many items at the start of `itemsToProcess` run one in each job. After a failed job these are the
	 * items the processing logic named to run again. It is always 0 for logic that does not implement
	 * IF_Async.Recoverable. It is read as 0 when it is not set.
	 */
	private Integer itemsToRunAloneCount
	{
		get
		{
			return itemsToRunAloneCount ?? 0;
		}
		set;
	}

	/**
	 * @description True for the job a batch step queues for the items handed back. That job does not run the finish
	 * step, because the batch runs it once, after its last step. It is read as false when it is not set.
	 */
	private Boolean isFinishStepRunByBatch
	{
		get
		{
			return isFinishStepRunByBatch ?? false;
		}
		set;
	}

	/**
	 * @description The ID of the first asynchronous job (Queueable or Batch) that was started.
	 * Used to monitor job progress via AsyncApexJob queries.
	 *
	 * @example
	 * Monitoring job progress:
	 * ```apex
	 * String jobId = processor.run();
	 * AsyncApexJob job = [SELECT Status, NumberOfErrors, JobItemsProcessed, TotalJobItems
	 * FROM AsyncApexJob WHERE Id = :jobId];
	 * // job.Status tells you how far the job has come, for example 'Processing' or 'Completed'
	 * ```
	 */
	private Id asyncJobId {get; set;}

	/**
	 * @description Constructor to provide the processing logic.
	 *
	 * @param processorLogic An implementation of Processable.
	 */
	public UTIL_AdaptiveAsynchronousProcessor(IF_Async.Processable processorLogic)
	{
		this();
		this.processorLogic = processorLogic;
		processSettings.processableClassName = resolveProcessableClassName();
	}

	/**
	 * @description Default constructor required for cloning in parallel queueables.
	 */
	public UTIL_AdaptiveAsynchronousProcessor()
	{
		itemsToProcess = new List<Object>();
	}

	/**
	 * @description Implements the processing logic by delegating to the provided interface.
	 *
	 * @param items The list of objects to process in this execution.
	 */
	private void innerExecute(List<Object> items)
	{
		if(processorLogic != null)
		{
			processorLogic.execute(items);
		}
	}

	/**
	 * @description Overrides the finish method to delegate to the Finishable interface, if implemented.
	 *
	 * @param context The BatchableContext provided by the platform.
	 */
	public void finish(Database.BatchableContext context)
	{
		if(processorLogic instanceof IF_Async.Finishable)
		{
			((IF_Async.Finishable)processorLogic).finish(context);
		}
	}

	/**
	 * @description Initializes the processor with an IF_Queryable to retrieve records.
	 * The query is executed when processing begins.
	 *
	 * @param queryable The IF_Queryable defining the query criteria.
	 *
	 * @return The INT_Process instance for method chaining.
	 */
	public INT_Process initialise(IF_Queryable queryable)
	{
		return initialise(queryable, null);
	}

	/**
	 * @description Initializes the processor with a list of objects.
	 * Use for in-memory items to avoid querying.
	 *
	 * @param items The list of objects to process.
	 *
	 * @return The INT_Process instance for method chaining.
	 */
	public INT_Process initialise(List<Object> items)
	{
		return initialise(null, items);
	}

	/**
	 * @description Initializes the processor, populates items, and determines the execution strategy.
	 *
	 * @param queryable The IF_Queryable defining the query criteria (optional).
	 * @param items The list of objects (optional).
	 *
	 * @return The configured INT_Process instance.
	 */
	private INT_Process initialise(IF_Queryable queryable, List<Object> items)
	{
		this.queryable = queryable;
		itemsToProcess = items;

		determineCorrectExecutionStrategy();

		if
		(
				processSettings.executionStrategy == IF_Async.AsynchronousExecutionStrategy.CHAINABLE ||
				processSettings.executionStrategy == IF_Async.AsynchronousExecutionStrategy.PARALLEL_QUEUEABLES
		)
		{
			if(queryable != null)
			{
				itemsToProcess = queryable.toList();
			}

			queueable = new AsyncProcessorQueueable(this);

			return queueable;
		}

		return this;
	}

	/**
	 * @description Determines which execution strategy to use based on configuration and context. A strategy set by the
	 * caller is kept. Under AUTO, logic with a finish step never gets PARALLEL_QUEUEABLES: parallel jobs would each call
	 * finish, and finish must run once, after the last item, so CHAINABLE is used in its place.
	 */
	private void determineCorrectExecutionStrategy()
	{
		if(processSettings.executionStrategy != IF_Async.AsynchronousExecutionStrategy.AUTO)
		{
			return;
		}

		resolveAutomaticExecutionStrategy();

		if
		(
				processorLogic instanceof IF_Async.Finishable &&
				processSettings.executionStrategy == IF_Async.AsynchronousExecutionStrategy.PARALLEL_QUEUEABLES
		)
		{
			processSettings.executionStrategy = IF_Async.AsynchronousExecutionStrategy.CHAINABLE;
		}
	}

	/**
	 * @description Chooses the strategy for AUTO from the context and the limits: BATCH by default, CHAINABLE inside a
	 * running asynchronous job, and in a synchronous transaction PARALLEL_QUEUEABLES or CHAINABLE when the items fit
	 * under the batch threshold.
	 */
	private void resolveAutomaticExecutionStrategy()
	{
		//Default to batch unless additional parameters allow queueable
		processSettings.executionStrategy = IF_Async.AsynchronousExecutionStrategy.BATCH;

		//If we cannot execute queries because of limits, deflect automatically to default (which is batch)
		if(queryable != null && (simulateQueryLimits || !canExecuteQueries()))
		{
			return;
		}

		Integer availableQueueables = simulateQueueableLimits ? 1 : UTIL_Limits.queueableJobs().remaining();

		if(availableQueueables > 0)
		{
			//If running in an async context (e.g., another Queueable, Batch, or Future),
			//we can (potentially) enqueue one more job, so we must use the chainable strategy.
			if(System.isQueueable() || System.isFuture() || System.isBatch())
			{
				processSettings.executionStrategy = IF_Async.AsynchronousExecutionStrategy.CHAINABLE;
				return;
			}

			//If running in a synchronous context, decide between parallel, chainable (else the default batch will be used)
			Integer itemCount = queryable != null ? queryable.count() : itemsToProcess.size();

			//If the item count exceeds the configured batch threshold, always use Batch Apex.
			if(itemCount <= processSettings.limitAtWhichToBatch)
			{
				Integer numQueueablesNeeded = (Integer)Math.ceil((Decimal)itemCount / Math.max(1, getQueueableJobSize()));

				if(numQueueablesNeeded <= availableQueueables)
				{
					//We have enough slots for full parallelism - this is the fastest option.
					processSettings.executionStrategy = IF_Async.AsynchronousExecutionStrategy.PARALLEL_QUEUEABLES;
				}
				else
				{
					//We don't have enough slots for parallel, but we have at least one.
					//Start a chain of Queueables. This is more efficient than Batch for this scenario.
					processSettings.executionStrategy = IF_Async.AsynchronousExecutionStrategy.CHAINABLE;
				}
			}
		}
	}

	/**
	 * @description Will return whether a query can be run to return the expected number of rows looking at DML limits
	 *
	 * @return True if the queries can be executed
	 */
	private static Boolean canExecuteQueries()
	{
		return UTIL_Limits.soqlQueries().remaining() > 0 && UTIL_Limits.soqlQueryRows().remaining() >= 2;
	}

	/**
	 * @description Starts the asynchronous processing based on the strategy determined during initialization. Under
	 * BATCH, logic with a finish step runs inside UTIL_StatefulAsynchronousBatch, which keeps its values between chunks;
	 * other logic runs as this processor.
	 *
	 * When the start fails, run writes an error log entry and throws the exception again. It writes no entry when
	 * Salesforce refused the start and the settings say the caller handles a refused start: the caller keeps its own
	 * record of it. Any other failure always writes its entry.
	 *
	 * @return The ID of the first started asynchronous job.
	 */
	public Id run()
	{
		try
		{
			switch on processSettings.executionStrategy
			{
				when PARALLEL_QUEUEABLES
				{
					return executeParallelQueueables();
				}
				when CHAINABLE
				{
					return executeChainableQueueable();
				}
				when else
				{
					warnWhenScopeSizeDoesNotFit(processSettings.batchJobSize);
					Database.Batchable<Object> batch = processorLogic instanceof IF_Async.Finishable ? (Database.Batchable<Object>)new UTIL_StatefulAsynchronousBatch(this) : this;
					return Database.executeBatch(batch, processSettings.batchJobSize);
				}
			}
		}
		catch(Exception error)
		{
			Boolean isRefusalHandledByCaller = error instanceof UTIL_Exceptions.LaunchRefusedException && processSettings.isLaunchRefusalHandledByCaller;
			if(!isRefusalHandledByCaller)
			{
				LOG_Builder.build().error(error).at(UTIL_System.getRuntimeTypeName(this) + '/run').emit();
			}
			throw error;
		}
	}

	/**
	 * @description Works out the retrieve chunk the platform reads for a query-backed batch at the given scope size: 100
	 * up to a scope of 100, 400 up to 400, 2,000 above that.
	 *
	 * @param scopeSize The scope size the batch is launched with.
	 *
	 * @return The chunk size.
	 */
	public static Integer computeRetrieveChunk(Integer scopeSize)
	{
		for(Integer chunkSize : RETRIEVE_CHUNK_SIZES)
		{
			if(scopeSize <= chunkSize)
			{
				return chunkSize;
			}
		}
		return RETRIEVE_CHUNK_SIZES[RETRIEVE_CHUNK_SIZES.size() - 1];
	}

	/**
	 * @description Finds the scope sizes nearest to the given one that divide their retrieve chunk exactly: the largest
	 * fitting size below it and the smallest above it. At or below 100 a fitting size is a divisor of 100; above 100
	 * it is one of 200, 400, 500, 1,000 and 2,000.
	 *
	 * @param scopeSize The scope size the batch is launched with.
	 *
	 * @return One or two sizes in ascending order, never the given size itself.
	 */
	public static List<Integer> findFittingScopeSizesAround(Integer scopeSize)
	{
		Integer below = null;
		Integer above = null;
		for(Integer candidate : FITTING_SCOPE_SIZES)
		{
			if(candidate < scopeSize)
			{
				below = candidate;
			}
			else if(candidate > scopeSize)
			{
				above = candidate;
				break;
			}
		}

		List<Integer> nearest = new List<Integer>();
		if(below != null)
		{
			nearest.add(below);
		}
		if(above != null)
		{
			nearest.add(above);
		}
		return nearest;
	}

	/**
	 * @description Writes one WARN entry when a query-backed batch is launched with a scope size that does not
	 * divide its retrieve chunk, naming the size, the chunk, the short run each chunk leaves and the nearest sizes
	 * that fit. An in-memory batch is immune and gets no entry, and neither does a size above the platform's maximum,
	 * which the platform refuses with an error of its own. The entry is fingerprinted by processable and size, so
	 * repeated launches fold into one problem.
	 *
	 * @param scopeSize The scope size the batch is launched with.
	 */
	private void warnWhenScopeSizeDoesNotFit(Integer scopeSize)
	{
		if(queryable == null || scopeSize > UTIL_SObjectDescribe.MAXIMUM_BATCH_SIZE)
		{
			return;
		}
		Integer chunkSize = computeRetrieveChunk(scopeSize);
		Integer shortRun = Math.mod(chunkSize, scopeSize);
		if(shortRun == 0)
		{
			return;
		}
		String fittingSizesText = String.join(findFittingScopeSizesAround(scopeSize), UTIL_String.COMMA + UTIL_String.SPACE);

		LOG_Builder.build()
				.warn(String.format(MESSAGE_SCOPE_SIZE_FORMAT, new List<Object> {scopeSize, chunkSize, shortRun, fittingSizesText}))
				.withFingerprintInternal(FINGERPRINT_SCOPE_SIZE + processSettings.processableClassName + UTIL_String.COLON + scopeSize)
				.withContext(CONTEXT_SCOPE_SIZE, scopeSize)
				.withContext(CONTEXT_RETRIEVE_CHUNK, chunkSize)
				.withContext(CONTEXT_FITTING_SCOPE_SIZES, fittingSizesText)
				.emitAt(UTIL_System.getRuntimeTypeName(this) + '/run');
	}

	/**
	 * @description Applies performance configuration settings to the processor.
	 * Overrides default settings if provided.
	 *
	 * @param configuration The configuration object with performance settings.
	 *
	 * @return The INT_Process instance for method chaining.
	 */
	public INT_Process configure(DTO_ProcessSettings configuration)
	{
		processSettings = configuration;
		processSettings.processableClassName = resolveProcessableClassName();
		return this;
	}

	/**
	 * @description Resolves the class name of the processing logic this processor runs. That name is the key the
	 * settings use to find the `AsynchronousJobSetting__mdt` record configuring the batch size, so a subscriber
	 * names the record after the Processable class they wrote.
	 *
	 * @return The runtime class name of the processing logic, or null when no logic has been supplied yet.
	 */
	private String resolveProcessableClassName()
	{
		return processorLogic == null ? null : UTIL_System.getRuntimeTypeName(processorLogic);
	}

	/**
	 * @description Executes parallel queueable strategy - enqueues multiple queueables simultaneously. When Salesforce
	 * refuses to start one of the jobs, the exception names the items of the refused job and of every job after it, in
	 * list order. The jobs queued before it run only if the caller catches the exception and its transaction goes on.
	 *
	 * @return The ID of the first enqueued queueable.
	 *
	 * @throws UTIL_Exceptions.LaunchRefusedException Salesforce refused to start a job; the exception names the items that
	 * were not started.
	 */
	@SuppressWarnings('PMD.OperationWithLimitsInLoop')
	private Id executeParallelQueueables()
	{
		String firstJobId;

		List<List<Object>> chunks = UTIL_List.partition(itemsToProcess, getQueueableJobSize());
		for(Integer chunkIndex = 0; chunkIndex < chunks.size(); chunkIndex++)
		{
			UTIL_AdaptiveAsynchronousProcessor clonedProcessor = (UTIL_AdaptiveAsynchronousProcessor)UTIL_System.getRuntimeType(this).newInstance();
			clonedProcessor.onClone(this);

			clonedProcessor.itemsToProcess = chunks[chunkIndex];
			clonedProcessor.processSettings = processSettings;
			clonedProcessor.queueable = new AsyncProcessorQueueable(clonedProcessor);
			queueable.configure(processSettings);

			Id jobId;
			try
			{
				jobId = enqueueWithOptionalDelay(clonedProcessor.queueable);
			}
			catch(Exception error)
			{
				throw new UTIL_Exceptions.LaunchRefusedException(error, collectItemsFromChunk(chunks, chunkIndex));
			}

			if(firstJobId == null)
			{
				firstJobId = jobId;
				asyncJobId = jobId;
			}
		}
		return firstJobId;
	}

	/**
	 * @description Puts the items of one chunk and of every chunk after it into one list, in list order. These are the
	 * items that were not started when Salesforce refused the job for that chunk.
	 *
	 * @param chunks The chunks the items were split into, one per job.
	 * @param firstChunkIndex The position of the chunk whose job was refused.
	 *
	 * @return The items of that chunk and of every later chunk.
	 */
	private static List<Object> collectItemsFromChunk(List<List<Object>> chunks, Integer firstChunkIndex)
	{
		List<Object> unsentItems = new List<Object>();
		for(Integer chunkIndex = firstChunkIndex; chunkIndex < chunks.size(); chunkIndex++)
		{
			unsentItems.addAll(chunks[chunkIndex]);
		}
		return unsentItems;
	}

	/**
	 * @description Executes chainable queueable strategy - enqueues single parent with chaining. When Salesforce refuses
	 * to start the job, the exception names every item.
	 *
	 * @return The ID of the parent queueable.
	 *
	 * @throws UTIL_Exceptions.LaunchRefusedException Salesforce refused to start the job; the exception names the items
	 * that were not started.
	 */
	private Id executeChainableQueueable()
	{
		try
		{
			return enqueueWithOptionalDelay(queueable);
		}
		catch(Exception error)
		{
			throw new UTIL_Exceptions.LaunchRefusedException(error, new List<Object>(itemsToProcess));
		}
	}

	/**
	 * @description Enqueues a queueable job with optional asyncOptions.
	 *
	 * @param job The queueable job to enqueue.
	 *
	 * @return The job ID of the enqueued job.
	 */
	private Id enqueueWithOptionalDelay(Queueable job)
	{
		if(processSettings.asyncOptions != null)
		{
			return System.enqueueJob(job, processSettings.asyncOptions);
		}
		return System.enqueueJob(job);
	}

	/**
	 * @description Protected virtual method to allow subclasses to copy state to a cloned instance.
	 * Called after `Type.newInstance()` during parallel Queueable enqueuing.
	 *
	 * @param originalProcessor The original processor instance from which to copy state.
	 */
	private void onClone(UTIL_AdaptiveAsynchronousProcessor originalProcessor)
	{
		processorLogic = originalProcessor.processorLogic;
	}

	/**
	 * @description Batchable start method that provides the Iterable for batch processing.
	 *
	 * @param context The BatchableContext provided by the platform.
	 *
	 * @return The Iterable<Object> for the batch execution.
	 */
	public Iterable<Object> start(Database.BatchableContext context)
	{
		return queryable != null ? queryable.toQueryLocator() : (Iterable<Object>)itemsToProcess;
	}

	/**
	 * @description Gives the processor a new, empty list of items. UTIL_StatefulAsynchronousBatch calls it once start has
	 * handed the items to the platform, so the items are not saved again after every chunk. The list start returned is
	 * not changed.
	 */
	public void clearItemsToProcess()
	{
		itemsToProcess = new List<Object>();
	}

	/**
	 * @description Batchable execute method that processes a chunk of items. Logic that implements IF_Async.Recoverable
	 * is then asked about the items as the step was given them, not about the copies it ran, and one Queueable job is
	 * queued for the items it hands back (see queueItemsHandedBack, and IF_Async.Recoverable for the rules).
	 *
	 * @param context The BatchableContext provided by the platform.
	 * @param localItems The batch of objects to process.
	 */
	public void execute(Database.BatchableContext context, Iterable<Object> localItems)
	{
		List<Object> itemsInStep = new List<Object>();
		try
		{
			for(Object item : localItems)
			{
				itemsInStep.add(item);
			}
			innerExecute(cloneItems(itemsInStep));
		}
		catch(Exception error)
		{
			LOG_Builder.build().error(error).at(UTIL_System.getRuntimeTypeName(this) + '/execute').emit();
			throw error;
		}

		List<Object> itemsHandedBack;
		try
		{
			itemsHandedBack = collectItemsNotRun(itemsInStep);
		}
		catch(Exception error)
		{
			logErrorForItems(LOG_Builder.build().error(error).forRecord(context.getJobId()), LOCATION_GET_ITEMS_NOT_RUN, itemsInStep);
			itemsHandedBack = new List<Object>();
		}
		queueItemsHandedBack(context, itemsHandedBack);
	}

	/**
	 * @description Queues one Queueable job, from inside a batch step, for the items the processing logic handed back.
	 * The job runs them all in one go and does not run the finish step: the batch runs it after its last step. When no
	 * job slot is free, or Salesforce refuses the job, nothing is queued and one error entry lists the items. The step
	 * itself still completes.
	 *
	 * @param context The context of the batch step.
	 * @param itemsHandedBack The items the processing logic handed back. When the list is empty, nothing happens.
	 */
	private void queueItemsHandedBack(Database.BatchableContext context, List<Object> itemsHandedBack)
	{
		if(itemsHandedBack.isEmpty())
		{
			return;
		}

		Integer freeJobSlots = simulateQueueableLimits ? 0 : UTIL_Limits.queueableJobs().remaining();
		if(freeJobSlots <= 0)
		{
			LOG_Builder.LogEntry entry = LOG_Builder.build().error(MESSAGE_NO_JOB_SLOT_FOR_ITEMS_HANDED_BACK).forRecord(context.getJobId());
			logErrorForItems(entry, LOCATION_QUEUE_ITEMS_HANDED_BACK, itemsHandedBack);
			return;
		}

		UTIL_AdaptiveAsynchronousProcessor nextProcessor = new UTIL_AdaptiveAsynchronousProcessor();
		nextProcessor.onClone(this);
		nextProcessor.processSettings = processSettings;
		nextProcessor.itemsToProcess = itemsHandedBack;
		nextProcessor.isFinishStepRunByBatch = true;

		try
		{
			enqueueWithOptionalDelay(new AsyncProcessorQueueable(nextProcessor));
		}
		catch(Exception error)
		{
			logErrorForItems(LOG_Builder.build().error(error).forRecord(context.getJobId()), LOCATION_QUEUE_ITEMS_HANDED_BACK, itemsHandedBack);
		}
	}

	/**
	 * @description Finishes and writes an error entry about some items. The entry lists the items.
	 *
	 * @param entry The error entry, already given its message or exception and linked to the job it is about.
	 * @param location The end of the location the entry is written from. The class name of this processor goes before it.
	 * @param items The items the entry lists.
	 */
	private void logErrorForItems(LOG_Builder.LogEntry entry, String location, List<Object> items)
	{
		entry.at(UTIL_System.getRuntimeTypeName(this) + location)
				.withContext(LOG_Engine.CONTEXT_JOB_SCOPE, joinItems(items))
				.emit();
	}

	/**
	 * @description Stops a run that would never end. A job must run at least one of its items. When a job that completed
	 * hands back every item it was given, those items are not queued again: one error entry names the processing logic
	 * and lists the items. The run goes on with the waiting items, if there are any.
	 *
	 * @param itemsInJob The items the job was given.
	 * @param itemsNotRun The items the job handed back.
	 * @param jobId The Id of the job.
	 *
	 * @return The items to queue again: the items handed back, or an empty list when the job handed back every item.
	 */
	private List<Object> dropItemsWhenNoneRan(List<Object> itemsInJob, List<Object> itemsNotRun, Id jobId)
	{
		if(itemsNotRun.isEmpty() || itemsNotRun.size() < itemsInJob.size())
		{
			return itemsNotRun;
		}

		String message = String.format(MESSAGE_NO_ITEM_RAN_FORMAT, new List<Object> {processSettings.processableClassName});
		logErrorForItems(LOG_Builder.build().error(message).forRecord(jobId), LOCATION_DROP_ITEMS_WHEN_NONE_RAN, itemsNotRun);
		return new List<Object>();
	}

	/**
	 * @description Asks the processing logic which items of a job that completed it did not run. Only logic that
	 * implements IF_Async.Recoverable is asked; for any other logic the answer is an empty list.
	 *
	 * @param itemsInJob The items the job was given.
	 *
	 * @return A new list with the items handed back, in the order the logic returned them.
	 */
	private List<Object> collectItemsNotRun(List<Object> itemsInJob)
	{
		if(processorLogic instanceof IF_Async.Recoverable)
		{
			return new List<Object>(((IF_Async.Recoverable)processorLogic).getItemsNotRun(itemsInJob) ?? new List<Object>());
		}
		return new List<Object>();
	}

	/**
	 * @description Works out what runs after a failed job, for logic that implements IF_Async.Recoverable. The items
	 * named to run again come first, and they run one in each job. The waiting items follow, at the normal job size.
	 *
	 * @param itemsToRunAgain The items of the failed job that may run again (see collectItemsToRunAgain).
	 */
	private void prepareItemsAfterFailedJob(List<Object> itemsToRunAgain)
	{
		List<Object> itemsLeft = new List<Object>(itemsToRunAgain);
		itemsToRunAloneCount += itemsLeft.size();
		itemsLeft.addAll(waitingItems);
		itemsToProcess = itemsLeft;
		waitingItems = new List<Object>();
	}

	/**
	 * @description Lists items as one text value for a log entry. A record is listed by its Id. Any other item is listed
	 * as its text value. The values are separated by commas.
	 *
	 * @param items The items to list.
	 *
	 * @return The items, separated by commas.
	 */
	private static String joinItems(List<Object> items)
	{
		List<String> itemTexts = new List<String>();

		for(Object item : items)
		{
			itemTexts.add(item instanceof SObject ? String.valueOf(((SObject)item).Id) : String.valueOf(item));
		}

		return String.join(itemTexts, UTIL_String.COMMA);
	}

	/**
	 * @description Returns the Queueable job size for processing.
	 *
	 * @return The number of items to process in each Queueable execution.
	 */
	private Integer getQueueableJobSize()
	{
		return processSettings.queueableJobSize = processSettings.queueableJobSize ?? (!itemsToProcess.isEmpty() ? itemsToProcess.size() : processSettings.batchJobSize);
	}

	/**
	 * @description Clones items to prevent modification of original objects during processing (if they are SObjects).
	 *
	 * @param sourceItems The list of items to clone.
	 *
	 * @return A new list with cloned items.
	 */
	private static List<Object> cloneItems(Iterable<Object> sourceItems)
	{
		List<Object> cloned = new List<Object>();

		for(Object item : sourceItems)
		{
			cloned.add(item instanceof SObject ? ((SObject)item).clone(true, true, false, false) : item);
		}

		return cloned;
	}

	/**
	 * @description Inner class that implements Queueable processing with chunking and error handling.
	 */
	private inherited sharing class AsyncProcessorQueueable implements Queueable, Finalizer, INT_Process, Database.AllowsCallouts, Database.RaisesPlatformEvents
	{
		/**
		 * @description The parent processor instance being wrapped for Queueable execution.
		 */
		private final UTIL_AdaptiveAsynchronousProcessor processor;

		/**
		 * @description Constructor for the Queueable wrapper.
		 *
		 * @param processor The parent processor instance to wrap.
		 */
		public AsyncProcessorQueueable(UTIL_AdaptiveAsynchronousProcessor processor)
		{
			this.processor = processor;
		}

		/**
		 * @description Applies configuration settings to the parent processor.
		 *
		 * @param configuration The configuration object with performance settings.
		 *
		 * @return The INT_Process instance for method chaining.
		 */
		public INT_Process configure(DTO_ProcessSettings configuration)
		{
			return processor.configure(configuration);
		}

		/**
		 * @description Starts the Queueable job by calling the parent processor's run method.
		 *
		 * @return The job ID of the started asynchronous process.
		 */
		public Id run()
		{
			return processor.run();
		}

		/**
		 * @description Executes the Queueable job, processing a chunk of items. The job first sets aside the items that
		 * wait for later jobs (see takeWaitingItems) and runs the rest. The items that logic implementing
		 * IF_Async.Recoverable hands back go before the waiting items (see IF_Async.Recoverable for the rules). The
		 * finish step runs when no item is left.
		 *
		 * @param context The QueueableContext provided by the platform.
		 */
		public void execute(QueueableContext context)
		{
			processor.asyncJobId = context.getJobId();

			System.attachFinalizer(this);

			processor.waitingItems = takeWaitingItems();

			List<Object> itemsInJob = processor.itemsToProcess;
			processor.innerExecute(cloneItems(itemsInJob));

			List<Object> itemsLeft = processor.dropItemsWhenNoneRan(itemsInJob, processor.collectItemsNotRun(itemsInJob), context.getJobId());
			itemsLeft.addAll(processor.waitingItems);
			processor.waitingItems = new List<Object>();

			processor.itemsToProcess = itemsLeft;

			if(itemsLeft.isEmpty() && !processor.isFinishStepRunByBatch)
			{
				processor.finish(new QueueableToBatchableContext(context));
			}
		}

		/**
		 * @description Leaves in `itemsToProcess` only the items this job runs, and returns the items that wait for later
		 * jobs, in their original order. After a failed job the items named to run again come first, one in each job.
		 * Otherwise a chain runs one part at the job size, and a job queued at once with others runs all its items.
		 *
		 * @return The items that wait for later jobs.
		 */
		private List<Object> takeWaitingItems()
		{
			if(processor.itemsToRunAloneCount > 0)
			{
				processor.itemsToRunAloneCount--;
				List<Object> itemsAfterThisOne = processor.itemsToProcess;
				processor.itemsToProcess = new List<Object> {itemsAfterThisOne.remove(0)};
				return itemsAfterThisOne;
			}

			// A chain splits its items here. Jobs queued at once were given their own part when they were queued.
			if(processor.processSettings.executionStrategy == IF_Async.AsynchronousExecutionStrategy.CHAINABLE)
			{
				return removeExtraItemsToProcess();
			}

			return new List<Object>();
		}

		/**
		 * @description Finalizer method that handles errors and queues the next job when items are left. When the job
		 * failed, it writes one ERROR log entry that lists the items of the failed job, and for logic that implements
		 * IF_Async.Recoverable it works out which items run after the failure (see prepareItemsAfterFailedJob).
		 *
		 * The next job is queued when items are left: in a chain after a job that completed, and at any time for logic that
		 * implements IF_Async.Recoverable (see there for its rules). When Salesforce refuses the next job, one error entry
		 * lists the items left and the job is not queued again.
		 *
		 * @param context The FinalizerContext provided by the platform.
		 */
		public void execute(FinalizerContext context)
		{
			Boolean hasJobFailed = ParentJobResult.UNHANDLED_EXCEPTION.equals(context.getResult());
			Boolean isRecoverable = processor.processorLogic instanceof IF_Async.Recoverable;

			if(hasJobFailed)
			{
				logUnhandledException(context);
			}

			if(hasJobFailed && isRecoverable)
			{
				processor.prepareItemsAfterFailedJob(collectItemsToRunAgain(context));
			}

			Boolean isChainAfterCompletedJob = !hasJobFailed && processor.processSettings.executionStrategy == IF_Async.AsynchronousExecutionStrategy.CHAINABLE;

			if(!processor.itemsToProcess.isEmpty() && (isRecoverable || isChainAfterCompletedJob))
			{
				AsyncProcessorQueueable nextQueueable = new AsyncProcessorQueueable(processor);

				try
				{
					processor.enqueueWithOptionalDelay(nextQueueable);
				}
				catch(Exception error)
				{
					logErrorWithJobScope(error, context.getAsyncApexJobId(), UTIL_System.getRuntimeTypeName(processor) + '/enqueueNextHop');
				}
			}
		}

		/**
		 * @description Asks the processing logic which items of the failed job may run again. When the failed job held a
		 * single item, the logic is not asked and that item is not run again: the error entry of the failed job names it.
		 *
		 * When the logic throws an exception while it answers, one error entry lists the items of the failed job and names
		 * the exception. The answer then counts as "no item may run again", and the waiting items still run.
		 *
		 * @param context The FinalizerContext provided by the platform.
		 *
		 * @return The items that may run again, in the order the logic returned them, or an empty list.
		 */
		private List<Object> collectItemsToRunAgain(FinalizerContext context)
		{
			if(processor.itemsToProcess.size() <= 1)
			{
				return new List<Object>();
			}

			try
			{
				return ((IF_Async.Recoverable)processor.processorLogic).getItemsToRunAgain(processor.itemsToProcess) ?? new List<Object>();
			}
			catch(Exception error)
			{
				logErrorWithJobScope(error, context.getAsyncApexJobId(), UTIL_System.getRuntimeTypeName(processor) + LOCATION_GET_ITEMS_TO_RUN_AGAIN);
				return new List<Object>();
			}
		}

		/**
		 * @description Splits items into chunks for Queueable processing, preserving original order.
		 *
		 * @return The list of items removed for subsequent processing.
		 */
		private List<Object> removeExtraItemsToProcess()
		{
			List<Object> splitItems = new List<Object>();

			//You need to have an entry in the list to add a new one at index zero!
			if(processor.itemsToProcess.size() > processor.getQueueableJobSize())
			{
				splitItems.add(processor.itemsToProcess.remove(processor.itemsToProcess.size() - 1));
			}

			while(processor.itemsToProcess.size() > processor.getQueueableJobSize())
			{
				// keep original order
				splitItems.add(0, processor.itemsToProcess.remove(processor.itemsToProcess.size() - 1));
			}

			return splitItems;
		}

		/**
		 * @description Logs an unhandled exception raised during Queueable execution, capturing the failed
		 * job's record scope as context. Queueable jobs have no platform auto-fired BatchApexErrorEvent
		 * (unlike Batch jobs, which implement Database.RaisesPlatformEvents), so the exception is surfaced
		 * through the framework log for subscribers to observe via LogEntryEvent__e / LogEntry__c.
		 *
		 * @param context The FinalizerContext containing the unhandled exception and job Id.
		 */
		private void logUnhandledException(FinalizerContext context)
		{
			logErrorWithJobScope(context.getException(), context.getAsyncApexJobId(), UTIL_System.getRuntimeTypeName(this) + '/logUnhandledException');
		}

		/**
		 * @description Writes one ERROR log entry for an error in this job, naming the job and the items not processed yet.
		 *
		 * @param error The error to write.
		 * @param jobId The Id of the job the entry is about.
		 * @param location Where the error happened, as the class name and the method name.
		 */
		private void logErrorWithJobScope(Exception error, Id jobId, String location)
		{
			LOG_Builder.build()
					.error(error)
					.at(location)
					.forRecord(jobId)
					.withContext(LOG_Engine.CONTEXT_JOB_SCOPE, joinItemsInScope())
					.emit();
		}

		/**
		 * @description Lists the items this processor has not processed yet, as one text value for a log entry (see
		 * joinItems). While a job runs, and in the finalizer of a failed job before anything else happens, these are the
		 * items of that job. When the next job is refused, they are every item left.
		 *
		 * @return The unprocessed items, separated by commas.
		 */
		private String joinItemsInScope()
		{
			return joinItems(processor.itemsToProcess);
		}
	}

	/**
	 * @description Adapter class to convert QueueableContext to BatchableContext for finish method compatibility.
	 */
	private class QueueableToBatchableContext implements Database.BatchableContext
	{
		/**
		 * @description Copied from the Queueable context when the adapter is built, and never changed after that.
		 */
		private final Id jobId;

		/**
		 * @description Constructor that wraps a QueueableContext.
		 *
		 * @param context The QueueableContext to wrap.
		 */
		public QueueableToBatchableContext(QueueableContext context)
		{
			jobId = context.getJobId();
		}

		/**
		 * @description Gives the finish logic the Id of the running Queueable job, where a batch would give its own job Id.
		 *
		 * @return The job ID.
		 */
		public Id getJobId()
		{
			return jobId;
		}

		/**
		 * @description Returns null, as Queueable jobs do not have child jobs.
		 *
		 * @return Always null.
		 */
		public Id getChildJobId()
		{
			return null;
		}
	}

	/**
	 * @description Interface defining the fluent API for initiating and configuring asynchronous processing.
	 */
	public interface INT_Process
	{
		/**
		 * @description Starts the asynchronous processing job, selecting Queueable or Batch Apex based on item count.
		 *
		 * @return The job ID of the first started asynchronous process.
		 */
		Id run();

		/**
		 * @description Applies performance configuration settings to the processor.
		 *
		 * @param settings The settings object with performance configurations.
		 *
		 * @return The INT_Process instance for method chaining.
		 */
		INT_Process configure(DTO_ProcessSettings settings);
	}

	/**
	 * @description Enhanced settings class with execution strategy and AsyncOptions support.
	 * Allows fine-tuning of batch and queueable execution parameters.
	 */
	public inherited sharing class DTO_ProcessSettings
	{
		/**
		 * @description Maximum number of items to process using Queueable execution.
		 * If exceeded, Batch Apex is used. Default: `Limits.getLimitQueryRows()`.
		 * =
		 */
		public Integer limitAtWhichToBatch
		{
			get
			{
				if(limitAtWhichToBatch == null)
				{
					limitAtWhichToBatch = UTIL_Limits.soqlQueryRows().maximum();
				}

				return limitAtWhichToBatch;
			}
			set;
		}

		/**
		 * @description The class name of the processing logic this job runs, stamped by the processor.
		 * It is the name of the `AsynchronousJobSetting__mdt` record that configures `batchJobSize`, so a
		 * subscriber names that record after the Processable class they wrote.
		 */
		public String processableClassName {get; set;}

		/**
		 * @description Number of items to process in each Batch Apex execution.
		 * When no size is set in code, the first read resolves it from the `AsynchronousJobSetting__mdt` record
		 * named for `processableClassName`, and falls back to 200 when no such record exists.
		 */
		public Integer batchJobSize
		{
			get
			{
				if(batchJobSize == null)
				{
					batchJobSize = SEL_AsynchronousJobSetting.getBatchSize(processableClassName);
				}
				return Math.max(1, batchJobSize);
			}
			set;
		}

		/**
		 * @description Number of items to process in each Queueable execution.
		 * Default: Total item count or `batchJobSize` if not set.
		 */
		public Integer queueableJobSize {get; set;}

		/**
		 * @description The execution strategy for queueable processing.
		 * Default: AUTO (framework decides based on context and limits).
		 */
		public IF_Async.AsynchronousExecutionStrategy executionStrategy
		{
			get
			{
				if(executionStrategy == null)
				{
					executionStrategy = IF_Async.AsynchronousExecutionStrategy.AUTO;
				}
				return executionStrategy;
			}
			set;
		}

		/**
		 * @description AsyncOptions for configuring queueable behavior, especially useful for tests.
		 * When set, this will be passed to System.enqueueJob calls.
		 */
		public AsyncOptions asyncOptions {get; set;}

		/**
		 * @description True when the code that starts the job catches a refused start itself and keeps its own record of
		 * it. When this is true, run writes no error log entry for a refused start, and still throws the refusal. Any
		 * other failure still writes its error entry. Default: false.
		 */
		public Boolean isLaunchRefusalHandledByCaller = false;

		/**
		 * @description Creates settings with nothing set. The batch threshold, the batch size and the execution strategy
		 * fill in their defaults the first time they are read; the other settings stay null until you set them.
		 */
		@SuppressWarnings('PMD.EmptyStatementBlock')
		public DTO_ProcessSettings()
		{
		}
	}
}