// Card rule and a time in milliseconds: proves that the shipped card rule MaskPaymentCard leaves a time in
// milliseconds alone and still hides a 13-digit card number, in an org where the package is installed.
//
// What it does:
// - Reads whether the rule kern__MaskPaymentCard and the target kern__ApiCall_All_PaymentCard are switched on.
//   When either is off, it prints a FAIL line and saves nothing.
// - Sets a savepoint, saves one API call whose Request Parameters hold a time in milliseconds (1795087137000, which
//   passes the Luhn check) and the 13-digit Visa test number 4222222222222, reads the field back, and rolls back to
//   the savepoint. Nothing stays in the org.
//
// Expected with the 1.13 code or later:
//   PASS: a time in milliseconds stays
//   PASS: the 13-digit Visa test number is hidden
// Expected with older code: "FAIL: a time in milliseconds was hidden", and the card line still PASS.
//
// A rule's Failure Action acts only when the rule throws an error, never when it matches. So on an org whose card
// rules are set to Block DML the save still goes through, masked, and the script prints the same lines. The FAIL line
// for a refused save is a guard only.

Integer passCount = 0;
Integer failCount = 0;

List<kern__MaskingRule__mdt> rules =
[
		SELECT kern__IsActive__c
		FROM kern__MaskingRule__mdt
		WHERE DeveloperName = 'MaskPaymentCard' AND NamespacePrefix = 'kern'
];
List<kern__MaskingTarget__mdt> targets =
[
		SELECT kern__IsActive__c
		FROM kern__MaskingTarget__mdt
		WHERE DeveloperName = 'ApiCall_All_PaymentCard' AND NamespacePrefix = 'kern'
];
Boolean ruleIsOn = !rules.isEmpty() && rules[0].kern__IsActive__c;
Boolean targetIsOn = !targets.isEmpty() && targets[0].kern__IsActive__c;
System.debug('MaskPaymentCard IsActive__c: ' + (rules.isEmpty() ? 'record not found' : String.valueOf(rules[0].kern__IsActive__c)));
System.debug('ApiCall_All_PaymentCard IsActive__c: ' + (targets.isEmpty() ? 'record not found' : String.valueOf(targets[0].kern__IsActive__c)));

if(!ruleIsOn)
{
	System.debug('FAIL: MaskPaymentCard is switched off');
	failCount++;
}

if(!targetIsOn)
{
	System.debug('FAIL: the target ApiCall_All_PaymentCard is switched off');
	failCount++;
}

if(ruleIsOn && targetIsOn)
{
	String timeInMilliseconds = '1795087137000';
	String visaTestNumber = '4222222222222';

	SavePoint beforeSave = Database.setSavepoint();

	try
	{
		kern__ApiCall__c call = new kern__ApiCall__c();
		call.kern__ServiceName__c = 'MaskCardTimestamp_ApiCall';
		call.kern__RequestParameters__c = '{"stamp":"' + timeInMilliseconds + '","card":"' + visaTestNumber + '"}';
		insert call;

		kern__ApiCall__c stored =
		[
				SELECT kern__RequestParameters__c
				FROM kern__ApiCall__c
				WHERE Id = :call.Id
		];
		String parameters = stored.kern__RequestParameters__c;
		System.debug('Stored RequestParameters__c: ' + (parameters == null ? 'null' : parameters));

		if(parameters == null || !parameters.contains('"card":"'))
		{
			System.debug('FAIL: the stored value could not be read: ' + (parameters == null ? 'null' : parameters));
			failCount++;
		}
		else
		{
			Boolean timeStays = parameters.contains('"stamp":"' + timeInMilliseconds + '"');
			Boolean cardHidden = !parameters.contains(visaTestNumber);
			System.debug(timeStays ? 'PASS: a time in milliseconds stays' : 'FAIL: a time in milliseconds was hidden');
			System.debug(cardHidden ? 'PASS: the 13-digit Visa test number is hidden' : 'FAIL: the 13-digit Visa test number was not hidden');
			passCount += (timeStays ? 1 : 0) + (cardHidden ? 1 : 0);
			failCount += (timeStays ? 0 : 1) + (cardHidden ? 0 : 1);
		}
	}
	catch(DmlException saveError)
	{
		System.debug('FAIL: the API call was not saved: ' + saveError.getMessage());
		failCount++;
	}
	finally
	{
		Database.rollback(beforeSave);
	}
}

System.debug('=== SUMMARY: ' + passCount + ' passed, ' + failCount + ' failed ===');
