//
//  main.m
//  Pantheon
//
//  Deliberately does NOT call NSApplicationMain(). That function's
//  job is to create NSApplication and auto-load NSMainNibFile
//  (MainMenu.xib) from Info.plist, then wire up its File's Owner
//  delegate outlet -- all of which requires editing the nib in
//  Interface Builder to point at a custom delegate class.
//
//  Since Pantheon's UI is built entirely in code (see
//  GB1AppDelegate.m), we skip the nib entirely: create the shared
//  NSApplication, set our delegate directly in code, and run. The
//  MainMenu.xib file can stay in the project unused -- it's simply
//  never loaded, since NSApplicationMain() is never called.
//

#import <Cocoa/Cocoa.h>
#import "GB1AppDelegate.h"

int main(int argc, char *argv[])
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    [NSApplication sharedApplication];

    GB1AppDelegate *delegate = [[GB1AppDelegate alloc] init];
    [NSApp setDelegate:delegate];

    [NSApp run];

    [delegate release];
    [pool release];
    return 0;
}
