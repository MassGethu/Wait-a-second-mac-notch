# Keep Awake

Integration status as of 3 December 2026: the companion, service, controller and tests are committed. The command-centre and app lifecycle wiring described below remain in the integration backlog. No privileged installation or live power-policy change was performed by this commit batch.

The command centre's Keep Awake button requests macOS administrator authorization, installs a root-owned recovery helper and LaunchDaemon, then runs `/usr/bin/pmset -a disablesleep 1`. This is the explicitly opted-in system-wide workaround for background work with the lid closed and no external display. It is separate from Apple's supported idle-sleep assertions. Actual closed-lid behavior must be checked on the target Mac and OS; thermal emergencies and power loss cannot be overridden reliably.

The clock menu selects 15 minutes, 30 minutes, one hour, two hours, or until off/restart. Changing duration starts the new duration at authorization completion and retains the original effective SleepDisabled value. Turn off restores that value immediately. The app also retains the existing idle-display assertion while running.

## Recovery

- Before any power change, the helper atomically saves and fully syncs a recovery record containing the original boolean setting, deadline, boot time, and transaction phase. An absent SleepDisabled key has the effective value false; restoration writes its effective value, rather than deleting the preference key.
- The root-owned helper and journal live in `/Library/Application Support/WaitaSecondIsland-KeepAwake`. The executable is copied from the signed app; launchd never executes a user-writable app bundle as root.
- `/Library/LaunchDaemons/com.waitasecond.island.keep-awake.plist` runs recovery at boot and every five seconds. Expiry is checked against the persisted deadline; restoration may occur a few seconds later according to launchd scheduling. Wall-clock adjustments can move the expiry.
- A kernel file lock serializes all transactions. Each pmset child inherits the lock through stdin, so killing the helper cannot let recovery race an in-flight power change.
- Interrupted starts and failed stops remain marked for immediate recovery. The journal is removed only after a successful restore and a read-back confirms the original setting. Failures retain it for subsequent retries.
- Quitting or crashing the app leaves the system timer running. Reopening reads the journal. A reboot ends every session, including an indefinite one, and restores the original setting when launchd runs after boot/unlock; it does not resume the session.
- Authorization cancellation and operation failures do not claim that sleep has been restored. Start/stop controls are disabled while authorization is in progress. No credentials are stored or logged.

This changes global sleep policy, including explicit sleep behavior, and can increase battery consumption and heat with the lid closed. If SleepDisabled was already true before starting, restoring the original setting intentionally leaves it true. Other administrators changing this setting during a session will have their change replaced by the saved original at restoration.

## Verification

Automated tests exercise original false/true, expiry, deadline replacement, reboot, indefinite sessions, interrupted starts, failed persistence, failed restore/read-back, durable journal reload, denied authorization, repeated clicks, app exit, and installer/AppleScript syntax. The signed bundle includes and signs `island-keep-awake` separately.

Live verification still requires approving the actual app's administrator prompt and testing expiry, early stop, forced app termination, and reboot on the target Mac. A live reboot/closed-lid test is not simulated by unit tests. Keep the Mac on a ventilated surface during these checks.

For manual recovery, run the installed helper with administrator privileges:

```sh
sudo '/Library/Application Support/WaitaSecondIsland-KeepAwake/island-keep-awake' stop
```

Do not delete the recovery journal or uninstall the job before restoration succeeds. After successful restoration, the job can optionally be removed:

```sh
sudo launchctl bootout system/com.waitasecond.island.keep-awake
sudo rm /Library/LaunchDaemons/com.waitasecond.island.keep-awake.plist
sudo rm -r '/Library/Application Support/WaitaSecondIsland-KeepAwake'
```
