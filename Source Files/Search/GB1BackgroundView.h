//
//  GB1BackgroundView.h
//  GB1Chat
//
//  A plain NSView doesn't claim first responder status when clicked,
//  which means clicking on empty background space (as opposed to an
//  actual control) never ends whatever text field is currently being
//  edited elsewhere in the window -- so notifications like
//  NSControl's "did end editing" never fire for those clicks.
//
//  Used in place of plain NSView for the sidebar and chat area
//  background containers, this makes any click on empty space
//  hand first-responder status to the window itself, which properly
//  ends any active field editing (e.g. restoring the search field's
//  placeholder text) no matter where the click lands.
//

#import <Cocoa/Cocoa.h>

@interface GB1BackgroundView : NSView
@end
