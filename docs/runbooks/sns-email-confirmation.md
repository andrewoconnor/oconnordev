# SNS alert email confirmation

Work in one account at a time: PRODUCTION, then TOOLS. Both use `oconnordev-alerts` in `us-east-1`. The AWS provider creates the subscription but does not wait for email confirmation. An apply alone does not establish delivery.

1. Review a tracked plan adding only `aws_sns_topic_subscription.alerts_backup`. Leave `alerts_email` in place. After applying, match the confirmation message to the account, topic and backup address. **Do not open the confirmation link.** Copy its URL privately. Do not put it in chat, logs, source or stack inputs.
2. In the matching AWS account, use the [SNS console](https://console.aws.amazon.com/sns/v3/home?region=us-east-1#/subscriptions) → Subscriptions → select the pending email → Confirm subscription. Paste the URL into the signed-in dialog and confirm. Alternatively, use [AWS’s signed CLI procedure](https://repost.aws/knowledge-center/prevent-unsubscribe-all-sns-topic) with `--authenticate-on-unsubscribe true` and the token from the URL.
3. Select the new subscription ARN, not the original one. In the same account, check:

   ```sh
   aws sns get-subscription-attributes --region us-east-1 --subscription-arn "$SUBSCRIPTION_ARN" \
     --query 'Attributes.{Pending:PendingConfirmation,Authenticated:ConfirmationWasAuthenticated}'
   ```

   Require `Pending` = `false` and `Authenticated` = `true`. A pending subscription is not protected delivery. If confirmed without authentication, keep the original active and replace the backup. Do not test by unsubscribing.
4. Publish a harmless, uniquely labeled test to the topic and verify it reaches the backup address, not just the original alias. Run a fresh tracked plan and check for zero changes. Do not replace the original until the backup passes both checks. Keep the backup active until the original address has been recreated, confirmed the same way and tested.
