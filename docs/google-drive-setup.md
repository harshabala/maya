# Google Drive: one-time setup

Maya has no server, so it needs its own name with Google. You make that name once, in your own Google account. It is free and involves no secret.

1. Open [Google Cloud](https://console.cloud.google.com/projectcreate) and create a project called Maya.
2. Turn on the [Google Drive API](https://console.cloud.google.com/apis/library/drive.googleapis.com) for it.
3. Open [Google Auth Platform](https://console.cloud.google.com/auth/overview) and choose **Get started**. Name the app Maya, choose **External**, and give your own address where it asks for one.
4. Under **Audience**, choose **Publish app**. In testing mode, Google signs you out every seven days.
5. Under **Clients**, create a client of type **iOS** with the bundle ID `com.harshabalakrishnan.maya`. Google has no separate Mac type that works without a secret, and this one does.
6. Copy the client ID into Maya, in Settings under Google Drive, and choose **Sign in with Google**.
7. Keep the recovery key somewhere other than this Mac.
8. Choose **Try it with a test file**.

Google may call Maya an unverified app when you sign in. It is asking about your own project.
