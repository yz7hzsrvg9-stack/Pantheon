#import "GB1ScriptCommands.h"
#import "GB1AppDelegate.h"

@implementation GB1AskScriptCommand
- (id)performDefaultImplementation
{
    NSString *prompt = [self directParameter];
    NSDictionary *arguments = [self evaluatedArguments];
    NSString *context = [arguments objectForKey:@"context"];
    NSString *errorMessage = nil;
    NSString *reply = [(GB1AppDelegate *)[NSApp delegate] scriptAskPrompt:prompt context:context error:&errorMessage];
    if (reply == nil) {
        [self setScriptErrorNumber:-1708];
        [self setScriptErrorString:(errorMessage != nil ? errorMessage : @"GB1 could not complete the request.")];
    }
    return reply;
}
@end

@implementation GB1CreateConversationScriptCommand
- (id)performDefaultImplementation
{
    NSString *name = [self directParameter];
    NSString *identifier = [(GB1AppDelegate *)[NSApp delegate] scriptCreateConversationNamed:name];
    if (identifier == nil) {
        [self setScriptErrorNumber:-1708];
        [self setScriptErrorString:@"GB1 is busy processing another request."];
    }
    return identifier;
}
@end

@implementation GB1LatestResponseScriptCommand
- (id)performDefaultImplementation
{
    return [(GB1AppDelegate *)[NSApp delegate] scriptLatestResponse];
}
@end

@implementation GB1ExportConversationScriptCommand
- (id)performDefaultImplementation
{
    NSString *path = [self directParameter];
    NSDictionary *arguments = [self evaluatedArguments];
    NSString *format = [arguments objectForKey:@"format"];
    NSString *errorMessage = nil;
    BOOL ok = [(GB1AppDelegate *)[NSApp delegate] scriptExportCurrentConversationToPath:path format:format error:&errorMessage];
    if (!ok) {
        [self setScriptErrorNumber:-1708];
        [self setScriptErrorString:(errorMessage != nil ? errorMessage : @"GB1 could not export the conversation.")];
        return nil;
    }
    return [NSNumber numberWithBool:YES];
}
@end
