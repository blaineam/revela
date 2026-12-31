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
  // GitHub's free Macs run the same suites (.github/pipeline.json); `soren pull` brings the results to the QA page.
  github: { repo: 'blaineam/revela', workflow: 'pipeline.yml' },
  suites: {
    // Store screenshots through Hank (iPhone, English): Hank boots/queues the simulator, pins the status bar, and rejects
    // leaked status bars, unsettled frames and blank frames. Any failed frame fails the suite.
    screenshots: { type: 'cmd', cmd: 'Tools/capture_screenshots_hank.sh', env: { CAP_DEVICES: 'iphone-6.9', CAP_LOCALES: '', HANK_SHOTS_OUT: 'soren-artifacts/hank-shots', KERN_SHOTS_OUT: 'soren-artifacts/hank-shots', SHOTS_DIR: 'soren-artifacts/hank-shots' }, description: 'Hank-driven iPhone store screenshots with capture guards', tags: ['screenshots'] },
    'screenshots-duo': { type: 'cmd', cmd: 'Tools/capture_duo_hank.sh', env: { CAP_LOCALES: '', HANK_SHOTS_OUT: 'soren-artifacts/hank-shots-duo', KERN_SHOTS_OUT: 'soren-artifacts/hank-shots-duo', HANK_DUO_OUT: 'soren-artifacts/hank-shots-duo' }, description: 'iPhone Duo cover + inner panels; Hank folds and unfolds the simulator', tags: ['duo'] },
    ios: {
      buildGroup: 'ios',   // one compile shared by ios, ipad (same scheme, platform, signing)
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
      buildGroup: 'ios',   // one compile shared by ios, ipad (same scheme, platform, signing)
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
    // XCUITest owns the simulator's foreground: another lane running tests on
    // the same named device at the same time steals it and turns this red
    // (Sami's iPad lane did, 2026-10-13: lab.leave went off-screen mid-tap).
    // So both UI suites run on DEDICATED simulators, booted for the suite and
    // shut down after it. Create them once (iOS 27.0 runtime):
    //   xcrun simctl create "Revela UI iPhone 17 Pro" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro com.apple.CoreSimulator.SimRuntime.iOS-27-0
    //   xcrun simctl create "Revela UI iPad Pro 13-inch (M5)" com.apple.CoreSimulator.SimDeviceType.iPad-Pro-13-inch-M5-12GB com.apple.CoreSimulator.SimRuntime.iOS-27-0
    // Not in requireGreen until it has a record of greens on a quiet device.
    ui: {
      type: 'xcodebuild-test',
      project: 'Revela.xcodeproj', scheme: 'RevelaUI',
      destination: 'platform=iOS Simulator,name=Revela UI iPhone 17 Pro,OS=27.0',
      shutdownSimulator: true,
      xcodegen: true,
      signing: { team: '8ZVSPZYSVF' },
      extraArgs: [...xcArgs, '-parallel-testing-enabled', 'NO'],
      buildGroup: 'ui',   // one compile shared by ui and ui-ipad
      description: 'XCUITest: studio, fridge, camera, shelf, reveal, stack, projector, lab, manual/ledger on iPhone',
      tags: ['regression'],
    },
    'ui-ipad': {
      type: 'xcodebuild-test',
      project: 'Revela.xcodeproj', scheme: 'RevelaUI',
      destination: 'platform=iOS Simulator,name=Revela UI iPad Pro 13-inch (M5),OS=27.0',
      shutdownSimulator: true,
      xcodegen: true,
      signing: { team: '8ZVSPZYSVF' },
      extraArgs: [...xcArgs, '-parallel-testing-enabled', 'NO'],
      buildGroup: 'ui',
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
