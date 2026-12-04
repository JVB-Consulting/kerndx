// SPDX-License-Identifier: Apache-2.0
/**
 * @description A container for shared global interfaces used by the asynchronous framework.
 *
 * @author Jason van Beukering
 *
 * @group Async Processing
 *
 * @date September 2025, December 2026
 *
 * @since 1.0
 *
 * @example
 * ```apex
 * public class MyProcessor implements IF_Async.Processable
 * {
 *     public void execute(List<Object> items)
 *     {
 *         // process items
 *     }
 * }
 * ```
 */
@SuppressWarnings('PMD.AvoidGlobalModifier')
global inherited sharing class IF_Async
{
	/**
	 * @description Enum defining different asynchronous execution strategies.
	 *
	 * @since 1.0
	 */
	global enum AsynchronousExecutionStrategy
	{
		/**
		 * @description Automatically decide between parallel, chainable, or batch based on data size and limits.
		 */
		AUTO,
		/**
		 * @description Force batch execution regardless of data size.
		 */
		BATCH,
		/**
		 * @description Force chainable queueable execution (single parent with chained children).
		 */
		CHAINABLE,
		/**
		 * @description Force parallel queueable execution (multiple queueables enqueued simultaneously). A processor that
		 * implements Finishable cannot use it, because its finish method would run once for every job: a launch that forces
		 * it for such a processor is refused, and AUTO never picks it for one.
		 */
		PARALLEL_QUEUEABLES
	}

	/**
	 * @description Interface for defining the core processing logic to be executed by an asynchronous job.
	 *
	 * @since 1.0
	 */
	global interface Processable
	{
		/**
		 * @description Executes the business logic on a list of items.
		 *
		 * @param items The list of objects to process in the current transaction.
		 *
		 * @since 1.0
		 */
		void execute(List<Object> items);
	}

	/**
	 * @description Optional interface for logic that runs once, after all items are processed. Implement it for cleanup,
	 * a summary or a notification.
	 *
	 * What finish promises:
	 * - It is called once, after the last chunk (a chunk is one group of items the job handles at a time).
	 * - It is called only when every chunk ran without throwing an exception. When a chunk failed, finish is not called,
	 * and the job's log has an error entry for the failed chunk. Under BATCH, the log also has one warning that finish
	 * was skipped. Under CHAINABLE, the chain stops at the job that threw, so finish is never reached. If you need to do
	 * work when a chunk fails, do it in execute.
	 * - A processor that catches its own errors in execute and goes on counts as having succeeded.
	 * - It sees the values your execute built, such as a count or a list of record Ids, as fields of your class.
	 *
	 * To keep those values from one chunk to the next, a batch saves your whole class after every chunk. Keep those
	 * fields small (a count or a list of Ids, not whole records) and mark any cache `transient` so it is not saved.
	 *
	 * Salesforce cannot save some values between chunks, such as a compiled `Pattern`, a `Matcher`, an `HttpRequest` or a
	 * describe result. If a field of your class that is not `static` holds one of them under BATCH, the batch can fail.
	 * Build such a value inside `execute`, or mark the field `transient`.
	 *
	 * Under BATCH, `context.getJobId()` in finish is the batch job. Under CHAINABLE it is the last job of the chain.
	 *
	 * A processor that implements this interface cannot run as PARALLEL_QUEUEABLES. AUTO never picks it for one, and a
	 * request that forces it is refused: `UTIL_AsynchronousJobLauncher.process` throws an IllegalArgumentException and
	 * no job is started.
	 *
	 * @since 1.0
	 */
	global interface Finishable
	{
		/**
		 * @description Called once, after the last chunk, and only when every chunk ran without throwing an exception.
		 * It sees the values your execute built.
		 *
		 * @param context The BatchableContext providing job details, such as the job ID.
		 *
		 * @since 1.0
		 */
		void finish(Database.BatchableContext context);
	}

	/**
	 * @description Optional interface, used inside this package only, for logic whose job can stop before it has run every
	 * item it was given, and whose items may be run again after the job failed. The job engine
	 * (UTIL_AdaptiveAsynchronousProcessor) asks the two questions below. Logic without this interface is never asked.
	 *
	 * Only the engine queues the jobs that follow: your job never queues a job itself, and never leaves an item behind
	 * with only a log entry. It hands the item back.
	 *
	 * - Items handed back run in the next job, in the order you return them, before the items still waiting for a job. A
	 * job must run at least one item: when it hands back every item, one error entry lists them and they are not queued
	 * again.
	 * - After a failed job the items you name run again, one in each job. Then the items still waiting for a job run at
	 * the normal job size.
	 * - When an answer throws, one error entry lists the items and the answer counts as no items. In a Queueable job a
	 * throw from getItemsNotRun fails the job instead. When Salesforce refuses the next job, one error entry lists the
	 * items left. For example, it refuses the job after the sixth failed job. The count covers the first job and every new
	 * job queued after it, not only failures in a row.
	 * - Under BATCH a step queues one job for the items it hands back, even when it hands back every item; that job is the
	 * one stopped when it runs none. The batch's finish step can run before that job, and a failed step is not asked which
	 * items may run again.
	 * - Logic that also has a finish step never runs as PARALLEL_QUEUEABLES. Its finish step runs once, in the job that
	 * runs the last item, even when an earlier job of the run failed, unless that job fails.
	 *
	 * @since 1.13
	 */
	public interface Recoverable
	{
		/**
		 * @description Gives back the items this job did not run, so that the engine runs them in a new job. The engine
		 * calls it after `execute` returned without an error, in the same transaction, before it decides whether the run
		 * is finished. It is never called after a job that failed.
		 *
		 * @param items The items the job was given, in the order the job was given them.
		 *
		 * @return The items the job did not run, or an empty list when it ran them all. Return only items from `items`.
		 *
		 * @since 1.13
		 */
		List<Object> getItemsNotRun(List<Object> items);

		/**
		 * @description Names the items of a failed job that may run again. Everything the failed job saved to the database
		 * was undone, so name only items that are safe to run a second time, never an item whose outbound call may already
		 * have left the org.
		 *
		 * Values the processor keeps in its own fields were not undone, and they carry into the next jobs: the processor
		 * resets its own values that belong to one job at the start of `execute`.
		 *
		 * The engine calls it after a job failed on an error nothing caught, in a new transaction that Salesforce starts
		 * after the failure, and only when the failed job held more than one item. Anything the job handed back before it
		 * failed is ignored: this answer alone decides what runs again.
		 *
		 * @param items The items the failed job was given, in the order the job was given them.
		 *
		 * @return The items that may run again, one in each job, or an empty list when none may.
		 *
		 * @since 1.13
		 */
		List<Object> getItemsToRunAgain(List<Object> items);
	}
}