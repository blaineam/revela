// QA gates for Revela — resolved by: node ../_shared/soren/soren.mjs run Revela
// The screenshot capture rig (Tools/capture_screenshots.sh) stays deliberately
// undeclared: soren's bare `run Revela` executes EVERY declared suite, and
// captures aren't a release gate.
//
// The RevelaShare extension builds with the app (embedded), so `ios`/`ipad`
// cover it; ShareExtensionTests asserts the embed, the App Group inbox
// hand-off, the revela:// door and the iPad orientation keys, so a
// project.yml rewrite that drops them again (as 4e92318 did) goes red.

// Diagnostics collection (`simctl diagnose`) can stall for its full 10-minute
// timeout on a shared simulator after a green run — skip it.
const xcArgs = ['-collect-test-diagnostics', 'never'];

export default {
  name: 'Revela',
  suites: {
    ios: {
      type: 'xcodebuild-test',
      project: 'Revela.xcodeproj', scheme: 'Revela',
      destination: 'platform=iOS Simulator,name=iPhone 17 Pro',
      xcodegen: true,
      // Signed so the App Group is real: the share-inbox test drains through
      // the actual group container (unsigned, containerURL is nil).
      signing: { team: '8ZVSPZYSVF' },
      extraArgs: xcArgs,
      description: 'RevelaTests on iPhone: ledger, roll store, develop pipeline, Photos archive, film + reels, lab',
      tags: ['regression'],
    },
    ipad: {
      type: 'xcodebuild-test',
      project: 'Revela.xcodeproj', scheme: 'Revela',
      destination: 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)',
      xcodegen: true,
      // Signed so the App Group is real: the share-inbox test drains through
      // the actual group container (unsigned, containerURL is nil).
      signing: { team: '8ZVSPZYSVF' },
      extraArgs: xcArgs,
      description: 'RevelaTests on iPad (the universal build; also stands in for Designed-for-iPad on Mac)',
    },
    // XCUITest (RevelaUITests, its own RevelaUI scheme so `ios`/`ipad` and the
    // screenshot rig keep the unit-only Revela scheme). The app runs in its
    // DEBUG -UITestMode: throwaway shelf, fixtures, stub camera, fast rituals.
    // XCUITest owns the simulator's foreground: another lane running UI tests
    // on the same named device at the same time steals it and turns this red.
    // Not in requireGreen until it has a record of greens on a quiet device.
    ui: {
      type: 'xcodebuild-test',
      project: 'Revela.xcodeproj', scheme: 'RevelaUI',
      destination: 'platform=iOS Simulator,name=iPhone 17 Pro',
      xcodegen: true,
      signing: { team: '8ZVSPZYSVF' },
      extraArgs: [...xcArgs, '-parallel-testing-enabled', 'NO'],
      derivedDataPath: '/tmp/soren-dd-revela-ui',
      description: 'XCUITest: studio, fridge, camera, shelf, reveal, stack, projector, lab, manual/ledger on iPhone',
      tags: ['regression'],
    },
    'ui-ipad': {
      type: 'xcodebuild-test',
      project: 'Revela.xcodeproj', scheme: 'RevelaUI',
      destination: 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)',
      xcodegen: true,
      signing: { team: '8ZVSPZYSVF' },
      extraArgs: [...xcArgs, '-parallel-testing-enabled', 'NO'],
      derivedDataPath: '/tmp/soren-dd-revela-ui-ipad',
      description: 'XCUITest on iPad, incl. landscape (also stands in for Designed-for-iPad on Mac)',
    },
    l10n: {
      type: 'cmd', cmd: 'node',
      args: ['../_shared/levi/levi.mjs', 'lint', '.', '--ci'],
      description: 'String catalog placeholder/format lint across the 8 languages (no AI)',
    },
  },
  release: { requireGreen: ['ios', 'ipad', 'l10n'] },
};
