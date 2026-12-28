# PL IPA Lab
Separate throwaway app (`com.personal.launcher.ipalab`) for the "add an IPA inside the launcher" plan. It never touches the launcher or its data.

0.1.x covers one question: can an app sign a library on the phone with the user's own certificate and load it?
It imports a `.p12`, checks that it belongs to the team that signed the app, signs a small self-written library, loads it, and loads it again after a restart. It does not import or run an IPA yet.

`Tests/` runs on the CI host with a throwaway certificate. Never commit a real `.p12`, key or profile.
