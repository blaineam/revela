// QA gates for Revela — resolved by: node ../_shared/soren/soren.mjs run Revela
// The screenshot capture rig (Tools/capture_screenshots.sh) stays deliberately
// undeclared: soren's bare `run Revela` executes EVERY declared suite, and
// captures aren't a release gate.
//
// Not declared yet: a `share-extension` build check. The RevelaShare target,
// its App Group entitlements and the revela:// URL scheme are not in
// project.yml (dropped by 4e92318), so there is nothing to build. Add the
// check, and an inbox hand-off test, when they are restored.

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
      extraArgs: xcArgs,
      description: 'RevelaTests on iPhone: ledger, roll store, develop pipeline, Photos archive, film + reels, lab',
      tags: ['regression'],
    },
    ipad: {
      type: 'xcodebuild-test',
      project: 'Revela.xcodeproj', scheme: 'Revela',
      destination: 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)',
      xcodegen: true,
      extraArgs: xcArgs,
      description: 'RevelaTests on iPad (the universal build; also stands in for Designed-for-iPad on Mac)',
    },
    l10n: {
      type: 'cmd', cmd: 'node',
      args: ['../_shared/levi/levi.mjs', 'lint', '.', '--ci'],
      description: 'String catalog placeholder/format lint across the 8 languages (no AI)',
    },
  },
  release: { requireGreen: ['ios', 'ipad', 'l10n'] },
};
