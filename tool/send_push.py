"""Send one push to every registered device, and prune the dead ones.

Run by .github/workflows/push-send.yml. It talks to two Google APIs with the
project's own service account:

  Firestore REST  - the tokens the app wrote, one document per device
  FCM HTTP v1     - the send itself

Nothing here is in the app, and the credential is a repository secret.
"""
import json
import os
import sys
import urllib.error
import urllib.request

from google.auth.transport.requests import Request
from google.oauth2 import service_account

PROJECT = 'mshaban-app'
SCOPE = 'https://www.googleapis.com/auth/cloud-platform'
TOKENS_URL = (
    'https://firestore.googleapis.com/v1/projects/%s/databases/(default)'
    '/documents/tokens?pageSize=300' % PROJECT
)
SEND_URL = (
    'https://fcm.googleapis.com/v1/projects/%s/messages:send' % PROJECT
)


def access_token(sa_json):
    creds = service_account.Credentials.from_service_account_info(
        json.loads(sa_json), scopes=[SCOPE]
    )
    creds.refresh(Request())
    return creds.token


def _call(url, token, method='GET', body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header('Authorization', 'Bearer %s' % token)
    if data is not None:
        req.add_header('Content-Type', 'application/json')
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, r.read().decode()
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()


def tokens(token):
    """Every registered token, following Firestore's pages."""
    out, url = [], TOKENS_URL
    while url:
        status, text = _call(url, token)
        if status != 200:
            raise SystemExit('Firestore read failed: %s %s' % (status, text[:300]))
        doc = json.loads(text)
        for d in doc.get('documents', []):
            name = d.get('name', '')
            fields = d.get('fields', {})
            value = fields.get('token', {}).get('stringValue') or name.rsplit('/', 1)[-1]
            out.append({
                'token': value,
                'name': name,
                'appVersion': fields.get('appVersion', {}).get('stringValue', ''),
                'platform': fields.get('platform', {}).get('stringValue', ''),
            })
        url = doc.get('nextPageToken') and (
            TOKENS_URL + '&pageToken=' + doc['nextPageToken']) or None
    return out


def send(token, device, title, body, route):
    message = {
        'message': {
            'token': device,
            'notification': {'title': title, 'body': body},
            'data': {'route': route},
            'android': {
                'priority': 'high',
                'notification': {
                    'channel_id': 'ms_push',
                    'icon': 'ic_notification',
                    'sound': 'default',
                },
            },
        }
    }
    status, text = _call(SEND_URL, token, 'POST', message)
    return status, text


def main():
    sa = os.environ.get('FIREBASE_SERVICE_ACCOUNT', '')
    if not sa.strip():
        raise SystemExit(
            'FIREBASE_SERVICE_ACCOUNT is empty: add the service account JSON as '
            'a repository secret with that exact name.'
        )
    title = os.environ.get('PUSH_TITLE', '').strip()
    body = os.environ.get('PUSH_BODY', '').strip()
    route = os.environ.get('PUSH_ROUTE', 'notices').strip() or 'notices'
    if not title or not body:
        raise SystemExit('a push needs a title and a body')

    token = access_token(sa)
    devices = tokens(token)
    print('registered devices: %d' % len(devices))
    if not devices:
        print('nothing to send to: no device has registered a token yet')
        return 0

    sent, pruned, failed = 0, 0, 0
    for d in devices:
        status, text = send(token, d['token'], title, body, route)
        if status == 200:
            sent += 1
            print('sent  %s… (%s)' % (d['token'][:12], d['appVersion'] or '?'))
            continue
        # UNREGISTERED / NOT_FOUND: the app was uninstalled or the token was
        # rotated away. INVALID_ARGUMENT: the stored string is not a token FCM
        # will ever accept - a leftover from a test, or a value that was
        # truncated somewhere. All three are dead in the same way, so all three
        # are pruned; otherwise one bad document fails every single send, and a
        # release publish fails with it.
        if (status == 404 or 'UNREGISTERED' in text or 'NOT_FOUND' in text
                or 'INVALID_ARGUMENT' in text):
            pruned += 1
            _call('https://firestore.googleapis.com/v1/' + d['name'], token, 'DELETE')
            print('pruned %s…' % d['token'][:12])
            continue
        failed += 1
        print('FAILED %s… -> %s %s' % (d['token'][:12], status, text[:400]))

    # The count that was read, next to what happened to it: a partial
    # failure has to be visible here, not only a total one.
    print('registered=%d sent=%d pruned=%d failed=%d'
          % (len(devices), sent, pruned, failed))
    if failed:
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
