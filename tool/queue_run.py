"""Send the notices the admin page queued, and record what happened to each.

Run by .github/workflows/push-queue.yml every five minutes, and by hand when
needed. The sender itself is not rewritten here: this imports send_push.py, so
the same service account, the same FCM call and the same pruning of dead tokens
run for a queued notice as for a release.

A request is claimed before it is sent: status pending -> sending, with the
document's updateTime as a precondition, so two runs can never send the same
notice. A request that sat in 'sending' for more than ten minutes is marked
failed instead of being sent again, because a duplicate notice is worse than a
late one.
"""
import json
import os
import sys
from datetime import datetime, timedelta, timezone

import send_push as sender

PROJECT = 'mshaban-app'
BASE = ('https://firestore.googleapis.com/v1/projects/%s/databases/(default)'
        '/documents' % PROJECT)
COL = 'pushRequests'
STALE_MINUTES = 10
BATCH = 10


def now_iso():
    return datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%S.%fZ')


def field(doc, name, kind='stringValue'):
    return (doc.get('fields', {}).get(name) or {}).get(kind)


def query(token, status):
    body = {'structuredQuery': {
        'from': [{'collectionId': COL}],
        'where': {'fieldFilter': {
            'field': {'fieldPath': 'status'},
            'op': 'EQUAL',
            'value': {'stringValue': status}}},
        'limit': BATCH}}
    st, text = sender._call(BASE + ':runQuery', token, 'POST', body)
    if st != 200:
        raise SystemExit('queue query failed: %s %s' % (st, text[:300]))
    rows = json.loads(text or '[]')
    return [r['document'] for r in rows if 'document' in r]


def patch(token, name, fields, precondition=None):
    mask = '&'.join('updateMask.fieldPaths=%s' % k for k in fields)
    url = 'https://firestore.googleapis.com/v1/%s?%s' % (name, mask)
    if precondition:
        url += '&currentDocument.updateTime=%s' % precondition
    return sender._call(url, token, 'PATCH', {'fields': fields})


def claim(token, doc):
    """pending -> sending. False means another run got there first."""
    st, text = patch(token, doc['name'], {
        'status': {'stringValue': 'sending'},
        'claimedAt': {'timestampValue': now_iso()},
    }, doc.get('updateTime'))
    if st == 200:
        return True
    print('claim lost on %s: %s %s' % (doc['name'].rsplit('/', 1)[-1], st, text[:200]))
    return False


def finish(token, doc, status, reason, sent=0, failed=0):
    st, text = patch(token, doc['name'], {
        'status': {'stringValue': status},
        'reason': {'stringValue': str(reason or '')[:500]},
        'sentCount': {'integerValue': str(int(sent))},
        'failedCount': {'integerValue': str(int(failed))},
        'finishedAt': {'timestampValue': now_iso()},
    })
    if st != 200:
        print('::error::could not record the result for %s: %s %s'
              % (doc['name'].rsplit('/', 1)[-1], st, text[:300]))
        return False
    return True


def stale(token):
    """A claim older than ten minutes is closed, never resent."""
    cutoff = datetime.now(timezone.utc) - timedelta(minutes=STALE_MINUTES)
    closed = 0
    for doc in query(token, 'sending'):
        claimed = field(doc, 'claimedAt', 'timestampValue') or ''
        try:
            when = datetime.strptime(claimed, '%Y-%m-%dT%H:%M:%S.%fZ').replace(tzinfo=timezone.utc)
        except ValueError:
            when = None
        if when is None or when < cutoff:
            if finish(token, doc, 'failed',
                      'stale claim: the run that took this request never finished, '
                      'so it was not sent again', 0, 0):
                closed += 1
    return closed


def deliver(token, doc, dry_run):
    title = field(doc, 'title') or ''
    body = field(doc, 'body') or ''
    route = field(doc, 'route') or 'notices'
    notice_id = field(doc, 'notice_id') or ''
    if not title.strip() or not body.strip():
        return finish(token, doc, 'failed', 'the request has no title or no body', 0, 0)
    if len(body) > 1500 or len(body.encode('utf-8')) > 3000:
        return finish(token, doc, 'failed',
                      'the message is too long: %d characters, %d bytes (limit 1500/3000)'
                      % (len(body), len(body.encode('utf-8'))), 0, 0)
    if len(title) > 80:
        return finish(token, doc, 'failed',
                      'the title is too long: %d characters (limit 80)' % len(title), 0, 0)
    if dry_run:
        print('dry-run: would send %r to every device' % title[:40])
        return finish(token, doc, 'sent', 'dry run: nothing was sent', 0, 0)

    devices = sender.tokens(token)
    print('request %s: %d device(s)' % (doc['name'].rsplit('/', 1)[-1], len(devices)))
    if not devices:
        return finish(token, doc, 'failed', 'no device has registered a token yet', 0, 0)
    sent = pruned = failed = 0
    for d in devices:
        status, text = sender.send(token, d['token'], title, body, route, notice_id)
        if status == 200:
            sent += 1
        elif (status == 404 or 'UNREGISTERED' in text or 'NOT_FOUND' in text
              or 'INVALID_ARGUMENT' in text):
            pruned += 1
            sender._call('https://firestore.googleapis.com/v1/' + d['name'], token, 'DELETE')
        else:
            failed += 1
            print('FAILED %s… -> %s %s' % (d['token'][:12], status, text[:300]))
    reason = 'sent=%d pruned=%d failed=%d' % (sent, pruned, failed)
    if sent == 0:
        return finish(token, doc, 'failed', 'no message was sent: ' + reason, sent, failed)
    if failed:
        return finish(token, doc, 'failed', 'partly sent: ' + reason, sent, failed)
    return finish(token, doc, 'sent', reason, sent, failed)


def main():
    dry_run = '--dry-run' in sys.argv
    sa = os.environ.get('FIREBASE_SERVICE_ACCOUNT', '')
    if not sa.strip():
        raise SystemExit('FIREBASE_SERVICE_ACCOUNT is empty: the workflow needs the '
                         'service account JSON as a repository secret.')
    token = sender.access_token(sa)
    closed = stale(token)
    if closed:
        print('closed %d stale claim(s)' % closed)
    todo = query(token, 'pending')
    print('pending requests: %d' % len(todo))
    done = 0
    for doc in todo:
        if not claim(token, doc):
            continue
        if deliver(token, doc, dry_run):
            done += 1
    print('handled %d of %d' % (done, len(todo)))
    return 0


if __name__ == '__main__':
    sys.exit(main())
