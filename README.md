# Pipeline failure helper

When a GitHub Actions workflow fails, this project reads the log, asks AI what went wrong, and emails you a simple explanation.

## How it works

```
Workflow fails
   -> "Explain failure" workflow starts and reads the failed log
   -> API Gateway      the front door, checks the GitHub token
   -> Lambda           hides secrets, then runs the steps below
        -> Bedrock     AI explains the error
        -> DynamoDB    saves the answer for 30 days
        -> SNS         emails the answer
   -> The answer also shows on the GitHub run page
```

## Folders

| Path | What it is |
|---|---|
| `lambda/handler.py` | The main code |
| `terraform/` | All AWS resources |
| `demo/app.py` | Small app that fails on purpose |
| `tests/` | Tests for the Lambda, no AWS needed |
| `.github/workflows/` | Test, Deploy, Demo app, Explain failure, Destroy |

## Set up (one time)

**1. Let this repo use your AWS role.** The role's trust policy must include this repo. GitHub may add ID numbers to the names in its token, so allow both forms under `token.actions.githubusercontent.com:sub`:

```json
"repo:pankajinsatyam/pipeline-failure-helper:*",
"repo:pankajinsatyam@50949478/pipeline-failure-helper@*:*"
```

Add these to the existing list. Do not remove the lines for your other repos.

**2. Add three secrets** (Settings > Secrets and variables > Actions > Secrets):

| Secret | Value |
|---|---|
| `AWS_ROLE_ARN` | Same as in your `eventbridge` repo |
| `TF_STATE_BUCKET` | Same as in your `eventbridge` repo |
| `ALERT_EMAIL` | Where to send the explanations |

**3. Run the Deploy workflow** from the Actions tab.

**4. Confirm the email.** AWS sends you a message. Click "Confirm subscription", or no emails will arrive.

**5. Add one variable** (same page, Variables tab): `EXPLAIN_URL`. The Deploy run page shows the value.

## Try it

1. Actions > **Demo app** > Run workflow, and choose a failure.
2. It fails on purpose. **Explain failure** then starts by itself.
3. Open that run to see the answer, and check your email.

To watch another workflow in this repo, add its name to the `workflows:` list in `explain-failure.yml`.

## Good to know

- **No stored passwords.** GitHub gives each run a short-lived token. API Gateway checks it is real, and the Lambda checks it belongs to your account.
- **Secrets in logs.** Common passwords and keys are hidden before the log goes to the AI. This does not catch everything, so never print secrets.
- **Where the log goes.** From Mumbai, the Nova 2 Lite model runs through a "global" profile, so AWS may process the log in another country. Fine for practice, but check company rules before real use.
- **AI can be wrong.** Treat the answer as a hint.
- **Clean up.** Run the **Destroy** workflow when you finish.
