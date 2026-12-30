# Replace an unauthenticated SNS email subscription

Both PRODUCTION and TOOLS use `andrew@oconnor.dev` on `oconnordev-alerts` in `us-east-1`. Schedule a quiet window: email alerts for the selected topic stop between deletion and confirmation. Finish one account before starting the other.

1. If the subscription is already authenticated and active, do not replace it. Otherwise, an ordinary plan rejects the unauthenticated subscription. On the affected Spacelift stack only, temporarily set `TF_CLI_ARGS_plan` to `-replace=aws_sns_topic_subscription.alerts_email`. Do not overwrite existing options. Trigger a fresh tracked `master` plan. Approve only a destroy-then-create replacement of that subscription (one add, zero changes, one destroy). Never replace the topic.
2. Remove the temporary option immediately after the run, even on failure. Discard other runs planned with it. The provider does not wait for email confirmation. Match the new subscription request to the account and topic. Ignore cancellation notices for the old subscription. **Do not click the confirmation link.** Copy the URL privately; never put it in chat, logs, source or stack inputs.
3. In the matching AWS account, use the [SNS console](https://console.aws.amazon.com/sns/v3/home?region=us-east-1#/subscriptions) → Subscriptions → select the pending email → Confirm subscription. Paste the URL into the signed-in dialog and confirm. Alternatively, use [AWS’s signed CLI procedure](https://repost.aws/knowledge-center/prevent-unsubscribe-all-sns-topic) with `--authenticate-on-unsubscribe true` and the token from the URL.
4. Select the new subscription ARN, not the original one. In the same account, check:

   ```sh
   aws sns get-subscription-attributes --region us-east-1 --subscription-arn "$SUBSCRIPTION_ARN" \
     --query 'Attributes.{Pending:PendingConfirmation,Authenticated:ConfirmationWasAuthenticated}'
   ```

   Require `Pending` = `false` and `Authenticated` = `true`. A pending subscription is not protected delivery. If confirmed without authentication, repeat the replacement for this account. Do not test by unsubscribing.
5. Publish a labeled test message to the topic and verify receipt at `andrew@oconnor.dev`. Require a clean fresh tracked plan without the replacement option before proceeding to another account.
