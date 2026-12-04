// SPDX-License-Identifier: Apache-2.0
/**
 * @description Release-testing inbound handler that is too costly for a job that runs several replays. Each request
 * saves one Account. The fifth request in one transaction also sets 130 savepoints first, and Salesforce counts each
 * savepoint as one DML statement. After four other replays in the same job, the fifth request goes over the limit of
 * 150 DML statements, and the job fails. A request that runs alone in its job is the first of its transaction, so it
 * sets no savepoints.
 * Section 86c replays the issues of this service through Retry Selected. It proves that the requests of a failed job
 * run again, each in a new job of its own, and are resolved.
 *
 * @see kern.API_Inbound
 *
 * @author your.name@company.com
 *
 * @group Web Services
 *
 * @date November 2026, December 2026
 */
public inherited sharing class API_RetryLiveCostlyInbound extends kern.API_Inbound
{
	/**
	 * @description The request, counted from the start of the transaction, that sets the savepoints: the fifth.
	 */
	private static final Integer COSTLY_REQUEST_NUMBER = 5;

	/**
	 * @description How many savepoints the fifth request sets. One replay uses about 7 DML statements, so four replays and
	 * this request use about 165, over the limit of 150. A request alone in its job is the first of its transaction and
	 * sets none.
	 */
	private static final Integer SAVEPOINT_COUNT = 130;

	/**
	 * @description How many requests this class has run in the current transaction.
	 */
	private static Integer requestsRun = 0;

	/**
	 * @description The Account that onSuccess inserted, kept so that updateResponseDTO can return its Id.
	 */
	private Account createdAccount;

	/**
	 * @description Sets the payloads: the incoming JSON is read into a DTO_Request and the answer is written from a
	 * DTO_Response.
	 */
	public override void configure()
	{
		super.configure();
		requestPayload = new DTO_Request();
		responsePayload = new DTO_Response();
	}

	/**
	 * @description Checks the request before any record is saved: the account name is required.
	 *
	 * @return One message when the account name is missing; an empty list when the request is valid.
	 */
	public override List<String> getValidationErrors()
	{
		List<String> errors = new List<String>();
		if(String.isBlank(((DTO_Request)requestPayload).accountName))
		{
			errors.add('Account Name is required');
		}
		return errors;
	}

	/**
	 * @description Saves one Account with doInsert. The fifth request of the transaction first sets the savepoints that
	 * make it too costly to share a job with four other replays.
	 */
	public override void onSuccess()
	{
		super.onSuccess();
		requestsRun++;
		if(requestsRun == COSTLY_REQUEST_NUMBER)
		{
			for(Integer index = 0; index < SAVEPOINT_COUNT; index++)
			{
				Database.setSavepoint();
			}
		}

		DTO_Request dto = (DTO_Request)requestPayload;
		createdAccount = new Account(Name = dto.accountName, Industry = dto.industry, Phone = dto.phone);
		doInsert(createdAccount);
	}

	/**
	 * @description Fills in the response with the new Account's Id when the request succeeded.
	 */
	public override void updateResponseDTO()
	{
		if(result.isSuccess)
		{
			DTO_Response dto = (DTO_Response)responsePayload;
			dto.success = true;
			dto.accountId = createdAccount.Id;
		}
	}

	/**
	 * @description The JSON body a caller sends.
	 */
	@JsonAccess(serializable='always' deserializable='always')
	public class DTO_Request extends kern.DTO_JsonBase
	{
		/**
		 * @description Name of the new Account. Required.
		 */
		public String accountName;
		/**
		 * @description Phone number copied to the Account. The subscriber artifacts' Account rule needs a Phone or a Website.
		 */
		public String phone;
		/**
		 * @description Industry copied to the Account. The subscriber artifacts' Account rule requires an Industry.
		 */
		public String industry;
	}

	/**
	 * @description The JSON body the caller gets back.
	 */
	@JsonAccess(serializable='always')
	public class DTO_Response extends kern.DTO_JsonBase
	{
		/**
		 * @description True when the Account was created. Not set when the request failed.
		 */
		public Boolean success;
		/**
		 * @description Id of the Account that was created.
		 */
		public String accountId;
	}
}
