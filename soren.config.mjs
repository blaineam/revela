// QA gates for Revela — resolved by: node ../_shared/soren/soren.mjs run Revela
// The screenshot capture rig (Tools/capture_screenshots.sh) stays deliberately
// undeclared: soren's bare `run Revela` executes EVERY declared suite, and
// captures aren't a release gate.
//
// The RevelaShare extension builds with the app (embedded), so `ios`/`ipad`
// cover it; ShareExtensionTests asserts the embed, the App Group inbox
// hand-off, the revela:// door and the iPad orientation keys, so a
// project.yml rewrite that drops them again (as 4e92318 did) goes red.

export default {
  name: 'Revela',
  suites: {
    // Store screenshots through Hank (iPhone, English): Hank boots/queues the simulator, pins the status bar, and rejects
    // leaked status bars, unsettled frames and blank frames. Any failed frame fails the suite.
    screenshots: { type: 'cmd', cmd: 'Tools/capture_screenshots_hank.sh', env: { CAP_DEVICES: 'iphone-6.9', CAP_LOCALES: '', HANK_SHOTS_OUT: 'soren-artifacts/hank-shots', KERN_SHOTS_OUT: 'soren-artifacts/hank-shots', SHOTS_DIR: 'soren-artifacts/hank-shots' }, description: 'Hank-driven iPhone store screenshots with capture guards', tags: ['screenshots'] },
    'screenshots-duo': { type: 'cmd', cmd: 'Tools/capture_duo_hank.sh', env: { CAP_LOCALES: '', HANK_SHOTS_OUT: 'soren-artifacts/hank-shots-duo', KERN_SHOTS_OUT: 'soren-artifacts/hank-shots-duo', HANK_DUO_OUT: 'soren-artifacts/hank-shots-duo' }, description: 'iPhone Duo cover + inner panels; Hank folds and unfolds the simulator', tags: ['duo'] },
    // The XCTest suites and the string lint run in the silent QA guest (never on the host):
    // scripts/guest-suite.sh hands itself to gate-in-guest and runs there on a fresh simulator.
    ios: {
      type: 'cmd', cmd: './scripts/guest-suite.sh', args: ['ios'],
      description: 'RevelaTests on iPhone: ledger, roll store, develop pipeline, Photos archive, film + reels, lab (in the guest)',
      tags: ['regression'],
    },
    ipad: {
      // The universal build; also stands in for Designed-for-iPad on Mac.
      type: 'cmd', cmd: './scripts/guest-suite.sh', args: ['ipad'],
      description: 'RevelaTests on iPad (in the guest)',
    },
    ui: {
      type: 'cmd', cmd: './scripts/guest-suite.sh', args: ['ui'],
      description: 'XCUITest: studio, fridge, camera, shelf, reveal, stack, projector, lab, manual/ledger on iPhone (in the guest)',
      tags: ['regression'],
    },
    'ui-ipad': {
      type: 'cmd', cmd: './scripts/guest-suite.sh', args: ['ui-ipad'],
      description: 'XCUITest on iPad, incl. landscape (in the guest)',
    },
    l10n: {
      type: 'cmd', cmd: './scripts/guest-suite.sh', args: ['l10n'],
      description: 'String catalog placeholder/format lint across the 8 languages (no AI, in the guest)',
    },
  },
  release: { requireGreen: ['ios', 'ipad', 'ui', 'ui-ipad', 'l10n'] },
};
