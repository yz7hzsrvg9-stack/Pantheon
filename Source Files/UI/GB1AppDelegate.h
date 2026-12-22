//
//  GB1AppDelegate.h
//  Pantheon
//
//  Coordinates the whole UI: builds the menu bar, chat window, and
//  preferences sheet entirely in code (no MainMenu.xib / Interface
//  Builder involved). main.m sets this as NSApp's delegate directly
//  rather than relying on NSApplicationMain()'s automatic nib
//  loading.
//
//  Now wired to the real Locai API via GB1Network, GB1JSON, and
//  KeychainManager. Network requests run on a background NSThread
//  (Tiger predates NSOperationQueue/GCD entirely) and hand results
//  back to the main thread via performSelectorOnMainThread:, since
//  all AppKit UI updates must happen on the main thread.
//
//  Written in old-style (pre-Objective-C 2.0) style: plain ivars,
//  no @property/@synthesize, no fast enumeration -- consistent with
//  the rest of Pantheon's Tiger-targeted code.
//

#import <Cocoa/Cocoa.h>
#import "GB1SearchField.h"

@interface GB1AppDelegate : NSObject
{
    NSWindow *window;
    NSSplitView *mainSplitView;
    NSView *chatAreaView;
    NSScrollView *chatScrollView;
    NSTextView *chatLogView;
    NSTextField *inputField;
    NSButton *sendButton;
    NSButton *attachTextButton;
    NSButton *stopSpeechButton;
    NSTextField *attachmentStatusLabel;
    NSPopUpButton *attachmentListPopup;
    NSButton *removeAttachmentButton;
    NSTextField *chatStatusLabel;
    NSPopUpButton *conversationModelPopup;
    NSTextField *emptyStateLabel;

    // Native built-in Help window, constructed lazily.
    NSWindow *helpWindow;
    NSTextField *helpSearchField;
    NSTableView *helpTopicsTableView;
    NSTextView *helpArticleTextView;
    NSMutableArray *helpTopics;
    NSMutableArray *filteredHelpTopics;

    // Preferences sheet (API key entry, plus the app-lock toggle,
    // "Speak Responses" toggle, and system prompt).
    NSWindow *preferencesWindow;
    NSPopUpButton *aiProviderPopup;
    NSTextField *apiBaseURLField;
    NSTextField *customModelField;
    NSTextField *apiKeyLabel;
    NSSecureTextField *apiKeyField;
    NSButton *appLockCheckbox;
    NSButton *speakResponsesCheckbox;
    NSPopUpButton *speechVoicePopup;
    NSSlider *speechRateSlider;
    NSTextField *speechRateValueLabel;
    NSTextField *systemPromptField;

    // Accessibility appearance controls. Stored in NSUserDefaults and
    // applied to every rendered conversation line.
    NSPopUpButton *userColourPopup;
    NSPopUpButton *assistantColourPopup;
    NSTextField *chatFontSizeField;
    NSStepper *chatFontSizeStepper;

    // Reads Preferences' "Speak Responses" setting and speaks GB1's
    // replies aloud when it's on. Initialized once in -init with the
    // default system voice.
    NSSpeechSynthesizer *speechSynthesizer;

    // API and rendering preferences.
    NSPopUpButton *modelPopup;
    NSButton *markdownCheckbox;
    NSTextField *apiStatusLabel;
    NSButton *testConnectionButton;

    // Explicit opt-in TLS trust override.  The bundled cacert.pem remains
    // authoritative unless the user enables this and selects a PEM file.
    NSButton *customCACheckbox;
    NSTextField *customCAPathLabel;
    NSButton *chooseCustomCAButton;

    NSString *latestTokenCountText;

    // External Knowledge preferences and one-shot approval state.
    NSPopUpButton *externalKnowledgePopup;
    NSPopUpButton *searchProviderPopup;
    NSTextField *searchProviderAPIKeyLabel;
    NSSecureTextField *braveAPIKeyField; // Generic selected-provider key field; retained name for source compatibility.
    NSTextField *externalKnowledgeStatusLabel;
    BOOL nextRequestExternalKnowledgeApproved;

    // Rename sheet -- a real NSWindow shown via beginSheet:, same
    // proven mechanism as preferencesWindow above. NOT an NSAlert
    // with a custom accessory view -- that approach turned out to be
    // unreliable on genuine Tiger (the accessory view's field wasn't
    // properly interactive), confirmed on real hardware, not assumed.
    NSWindow *renameSheet;
    NSTextField *renameTextField;
    NSTextField *renameInstructionLabel;
    NSString *folderBeingRenamed;

    NSWindow *organisationSheet;
    NSTextField *organisationFolderField;
    NSTextField *organisationTagsField;

    // Set/Change Password sheet -- same reasoning as renameSheet.
    NSWindow *setPasswordSheet;
    NSSecureTextField *newPasswordField;
    NSSecureTextField *confirmPasswordField;

    // App-lock prompt, shown modally at launch (before the main
    // window appears) if AppLockManager reports app-lock is enabled.
    // Built once per launch, right when it's needed.
    NSWindow *appLockWindow;
    NSSecureTextField *appLockPasswordField;
    NSTextField *appLockErrorLabel;
    BOOL appLockUnlockSucceeded;

    // --- Main split view and sidebar ---
    // The divider position is user-resizable and persisted in NSUserDefaults.
    // sidebarView is the left pane; chatAreaView is the right pane.
    // --- Sidebar ---
    NSView *sidebarView;
    GB1SearchField *searchField;
    NSPopUpButton *conversationFilterPopup;
    NSTextField *conversationsLabel;
    NSScrollView *conversationScrollView;
    NSTableView *conversationTableView;
    NSMenu *conversationContextMenu;
    NSButton *newConversationButton;
    NSButton *renameConversationButton;
    NSButton *deleteConversationButton;

    // The conversations actually shown in the sidebar list: a subset
    // of allConversations matching the current search text (all of
    // them, if the search field is empty), sorted by most-recently-
    // updated first. Rebuilt by -refreshDisplayedConversations
    // whenever allConversations changes or the search text changes.
    NSMutableArray *displayedConversations;
    NSMutableSet *collapsedFolders;
    NSMutableDictionary *folderStatuses;

    // Full running conversation (array of NSDictionary, each with
    // "role" and "content" keys) sent with every request so the
    // assistant has context from earlier turns.
    //
    // This is always a direct reference to the NSMutableArray stored
    // under currentConversation's "messages" key below -- the two
    // are kept in sync by sharing the same object, not by copying
    // back and forth.
    NSMutableArray *conversationHistory;

    // Every conversation that has at least one message in it,
    // loaded from and persisted back to the encrypted
    // conversations.plist. Each element is an NSMutableDictionary
    // with keys "id", "title", "messages" (NSMutableArray, same
    // shape as conversationHistory), "createdAt", and "updatedAt".
    NSMutableArray *allConversations;

    // The conversation dictionary conversationHistory currently
    // belongs to. Added to allConversations the moment it's created
    // (see -beginNewCurrentConversation), so it shows up in the
    // sidebar immediately, even before it has any messages.
    NSMutableDictionary *currentConversation;

    // If the user tries to send a message before an API key has
    // been entered, we stash it here, show the preferences sheet,
    // and automatically send it once a key is saved.
    NSString *pendingMessageAfterKeyEntry;

    // Up to five text-readable attachments waiting for the next send.
    // Each dictionary stores path, name, content, type and byteSize.
    NSMutableArray *pendingAttachments;

    // The conversation that owns the one active request. Selection may
    // change while the network operation continues.
    NSMutableDictionary *processingConversation;
    NSString *processingConversationID;

    // Tracks the limited Dock attention request so requests never stack.
    int currentAttentionRequestID;

    // Guards against firing a second request while one is already
    // in flight (Pantheon only ever has one request at a time).
    BOOL requestInFlight;
    BOOL modelDiscoveryInFlight;
    BOOL refreshModelsAgain;
    NSDictionary *testedModels;   /* list fetched while Preferences is open; dropped by Cancel */
    NSString *loadedAPIKey;   /* the saved key as put in the Preferences field */
    NSString *confirmedKeyAddress;   /* provider and server that key may go to, until Preferences is reopened */
    BOOL requestCancelledByUser;

    // Range of the "Pantheon: Thinking..." placeholder line currently
    // sitting in the chat log while a request is in flight, if any --
    // set by -appendTypingIndicator, consumed by -removeTypingIndicator.
    NSRange typingIndicatorRange;

    // Incremental assistant reply shown as plain text while SSE streaming
    // is active. It is replaced once by fully rendered Markdown at completion.
    NSRange streamingMessageRange;
    unsigned int streamingInsertionLocation;
    BOOL streamingReplyVisible;

    // The network thread only appends copied fragments under this lock.
    // AppKit consumes them on the main thread at a controlled refresh rate.
    NSLock *streamingBufferLock;
    NSMutableString *pendingStreamingText;
    NSTimer *streamingDrainTimer;

    // --- Pantheon 2 ---
    // Landscape About window, built lazily.
    NSWindow *aboutWindow;

    // Edit and Resend: index into conversationHistory of the user message
    // being edited, or -1. Nothing is removed until the edit is sent.
    int editingMessageIndex;
    NSString *editingSavedInput;

    // Model Prices sheet (user-entered prices; blank means unknown).
    NSWindow *pricesSheet;
    NSTextField *pricesModelLabel;
    NSTextField *pricesInputField;
    NSTextField *pricesOutputField;
    NSTextField *pricesCurrencyField;

    // Bonjour discovery of Minerva (Minerva provider only). The search runs
    // on the main run loop for a few seconds; no threads are involved.
    NSTextField *customModelLabel;
    NSTextField *workspaceIDField;   /* Anthropic only; shares the custom model row */
    NSPopUpButton *minervaNetworkPopup;
    NSButton *minervaFindButton;
    NSNetServiceBrowser *minervaBrowser;
    NSMutableArray *minervaPendingServices;
    NSMutableArray *minervaFoundEntries;
    int minervaSearchPurpose;   // 0 none, 1 Preferences, 2 offer after failure
    BOOL minervaOfferMade;      // the offer is made at most once per launch
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification;
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender;

// Triggered by pressing Return in the input field, or clicking Send.
- (void)sendMessage:(id)sender;

// Triggered by File > New Conversation (Cmd+N). Archives the current
// conversation (already saved incrementally as messages come in) and
// starts a fresh one, clearing the visible log.
- (void)newConversation:(id)sender;

// Triggered by File > Export Conversation... Writes the current
// conversation as a plain-text transcript via NSSavePanel.
- (void)exportConversation:(id)sender;

// AppKit calls this automatically on the delegate just before the
// app quits. Final safety-net save -- conversations are also saved
// incrementally after every completed exchange, not just here.
- (void)applicationWillTerminate:(NSNotification *)notification;

// Appends a line to the chat log in the form "sender: message",
// followed by a blank line, and scrolls the log to the bottom.
- (void)appendChatLineWithSender:(NSString *)senderName message:(NSString *)message;

// Shows the API key entry sheet. Also reachable via the app menu's
// "Preferences..." item.
- (void)showPreferencesSheet;

@end
