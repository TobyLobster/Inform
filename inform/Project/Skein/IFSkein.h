//
//  IFSkein.h
//  Inform
//
//  Created by Toby Nelson in 2015
//

#import <Foundation/Foundation.h>
#import <ZoomView/ZoomView.h>

@class IFSkeinItem;

NS_ASSUME_NONNULL_BEGIN

static NSNotificationName const IFSkeinChangedNotification = @"IFSkeinChangedNotification";
static NSNotificationName const IFSkeinReplacedNotification = @"IFSkeinReplacedNotification";
static NSString* const IFSkeinChangedAnimateKey = @"IFSkeinChangedAnimateKey";
static NSString* const IFSkeinKeepActiveVisibleKey = @"IFSkeinKeepActiveVisibleKey";

static NSNotificationName const IFSkeinSelectionChangedNotification = @"IFSkeinSelectionChangedNotification";
static NSString* const IFSkeinSelectionChangedItemKey = @"IFSkeinSelectionChangedItemKey";

@class IFProject;

NS_SWIFT_UI_ACTOR
@interface IFSkein : NSObject <ZoomViewOutputReceiver>

// Retrieving the root / active / selected skein item
@property (nonatomic, readonly, strong) IFSkeinItem * rootItem;
@property (nonatomic, strong, nullable) IFSkeinItem * activeItem;
@property (nonatomic, strong, nullable) IFSkeinItem * winningItem;
@property (nonatomic)                 BOOL          skeinChanged;


// Get the list of commands previously executed
@property (nonatomic, readonly, strong) NSMutableArray<NSString*>* previousCommands;

- (instancetype) init NS_UNAVAILABLE NS_DESIGNATED_INITIALIZER;
- (instancetype) initWithProject:(nullable IFProject*) theProject NS_DESIGNATED_INITIALIZER;

// Acting as an output receiver
- (void) inputCommand:   (NSString*) command;
- (void) inputCharacter: (NSString*) character;
- (void) outputText:     (NSString*) outputText;
- (void) waitingForInput;
- (void) interpreterRestart;
- (void) interpreterStop;

- (BOOL) isTheWinningItem: (nullable IFSkeinItem *) item;

// Dirty flags
/// Does the skein need laying out?
-(void) setLayoutDirty;

/// Has the skein changed since we last reset the flag?
/// Used to detect whether the skein actually changed due to executing a command in a story,
/// which then is used to mark the document as changed, ie. needing save.
-(void) setSkeinChanged;
-(void) projectDidChange;

// Notification of change
- (void) postSkeinChangedWithAnimate: (BOOL) animate
                   keepActiveVisible: (BOOL) keepActiveVisible;


// Creating an input receiver
+ (nullable id<ZoomViewInputSource>) inputSourceFromSkeinItem: (nullable IFSkeinItem*) item1
                                                       toItem: (nullable IFSkeinItem*) item2;


// Converting to strings / other file formats
- (NSString*) transcriptToPoint: (nullable IFSkeinItem*) item;

@property (NS_NONATOMIC_IOSONLY, readonly, strong, nullable) IFSkeinItem *nodeToReport;
@property (NS_NONATOMIC_IOSONLY, readonly, copy) NSString *reportStateForSkein;

// Dragging
/// Current item being dragged
@property (nonatomic, nullable) IFSkeinItem*   draggingItem;
/// Where the winning knot is in the copy of the dragged thread that a drop has added
@property (nonatomic, nullable) IFSkeinItem*   draggedWinningItem;
/// Used to animate after dragging
@property (nonatomic) BOOL           draggingSourceNeedsUpdating;

// Undo helpers
- (void) setParentOf:                   (IFSkeinItem*) item parent:         (nullable IFSkeinItem*) newParent;
- (void) removeFromChildrenArrayOf:     (IFSkeinItem*) item itemToRemove:   (IFSkeinItem*) itemToRemove;
- (void) addToChildrenArrayOf:          (IFSkeinItem*) item itemToAdd:      (IFSkeinItem*) itemToAdd;
- (void) setCommandOf:                  (IFSkeinItem*) item command:        (nullable NSString*) newCommand;
- (void) setIdealOf:                    (IFSkeinItem*) item ideal:          (nullable NSString*) newIdeal;
- (void) setActualOf:                   (IFSkeinItem*) item actual:         (nullable NSString*) newActual;
- (void) setIsTestSubItemWithNSNumberOf:(IFSkeinItem*) item isTestSubItemWithNSNumber: (NSNumber*)newIsTestSubItem;

@end

#pragma mark - Dealing with/creating XML data

/// Dealing with/creating XML data
@interface IFSkein(IFSkeinXML)

/// Create XML string for output
@property (NS_NONATOMIC_IOSONLY, getter=getXMLString, readonly, copy) NSString *XMLString;
/// Read XML input into skein data structure
- (BOOL)        parseXmlData: (NSData*) data;

@end

NS_ASSUME_NONNULL_END
