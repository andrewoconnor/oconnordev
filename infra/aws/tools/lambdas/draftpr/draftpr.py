import json
import os
import re
from contextlib import closing
from http.client import HTTPSConnection

REPO = "andrewoconnor/oconnordev"
MAX_RESPONSE = 1024 * 1024


def github_token():
    import boto3
    from botocore.config import Config

    store = boto3.client(
        "secretsmanager",
        config=Config(
            connect_timeout=1, read_timeout=1, retries={"total_max_attempts": 1}
        ),
    )
    secret = store.get_secret_value(SecretId=os.environ["SECRET_ARN"])
    token = json.loads(secret["SecretString"])[os.environ["PAT_KEY"]]
    if not isinstance(token, str) or not token:
        raise ValueError
    return token


def read_pr(client):
    response = client.getresponse()
    if response.status != 200:
        raise ValueError
    data = response.read(MAX_RESPONSE + 1)
    if len(data) > MAX_RESPONSE:
        raise ValueError
    return json.loads(data), response.getheader("ETag")


def handler(event, context):
    try:
        custom = context.client_context.custom
        if (
            custom.get("bedrockAgentCoreToolName") != "draftpr___updateDescription"
            or not isinstance(event, dict)
            or set(event) != {"pullNumber", "body"}
        ):
            return {"error": "Invalid description request"}
        number, body = event["pullNumber"], event["body"]
        if (
            type(number) is not int
            or not 0 < number <= 2147483647
            or not isinstance(body, str)
            or len(body) > 65536
        ):
            return {"error": "Invalid description request"}
        path = f"/repos/{REPO}/pulls/{number}"
        headers = {
            "Authorization": f"Bearer {github_token()}",
            "User-Agent": "hermes-draftpr",
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
        }
        with closing(HTTPSConnection("api.github.com", timeout=3)) as client:
            client.request("GET", path, headers=headers)
            pr, etag = read_pr(client)
            if not eligible(pr, number):
                return {
                    "error": "Only open same-repository hermes/* drafts are eligible"
                }
            if not etag or not re.fullmatch(r'"[0-9a-fA-F]+"', etag):
                return {"error": "Missing strong PR validator"}
            client.request(
                "PATCH",
                path,
                body=json.dumps({"body": body}),
                headers={
                    **headers,
                    "Content-Type": "application/json",
                    "If-Match": etag,
                },
            )
            updated, _ = read_pr(client)
            if not eligible(updated, number) or updated["body"] not in (
                [None, ""] if not body else [body]
            ):
                raise ValueError
            return {"updated": True, "pullNumber": number}
    except Exception:
        return {"error": "Update unconfirmed; read the PR before retrying"}


def eligible(pr, number):
    base, head = pr["base"], pr["head"]
    return (
        pr["number"] == number
        and pr["state"] == "open"
        and pr["draft"] is True
        and pr["merged"] is False
        and base["repo"]["full_name"] == head["repo"]["full_name"] == REPO
        and base["repo"]["id"] == head["repo"]["id"] == 183514975
        and re.fullmatch(r"hermes/.+", head["ref"]) is not None
    )
