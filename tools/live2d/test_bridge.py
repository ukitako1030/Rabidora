import unittest
from bridge import FormTracker

class TrackerTest(unittest.TestCase):
    def test_sync_changes_and_reset(self):
        tracker = FormTracker()
        state = {'players': [{'form': False}, {'form': True}]}
        events = tracker.update(1, state)
        self.assertEqual([(x['character'], x['form'], x['reason']) for x in events],
                         [('luna', False, 'sync'), ('athena', True, 'sync')])
        self.assertEqual(tracker.update(1, state), [])
        state['players'][0]['form'] = True
        self.assertEqual([(x['character'], x['reason']) for x in tracker.update(1, state)], [('luna', 'change')])
        self.assertEqual(len(tracker.update(2, state)), 2)
        self.assertEqual([e['reason'] for e in tracker.update(2, {})], ['reset', 'reset'])
        self.assertEqual(len(tracker.update(2, state)), 2)
        self.assertEqual(tracker.update(2, {'players': [{'form': 'false'}, {'form': True}]}), [])

    def test_quick_transform_is_delivered_once(self):
        t = FormTracker()
        state = {'players': [{'form': False}, {'form': False}]}
        t.update(4, state)
        state['events'] = [{'seq': 1, 'actor': 0, 'event': 'transform'},
                           {'seq': 2, 'actor': 0, 'event': 'revert'}]
        self.assertEqual([e['form'] for e in t.update(4, state)], [True, False])
        self.assertEqual(t.update(4, state), [])

if __name__ == '__main__':
    unittest.main()
