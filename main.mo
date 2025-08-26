import Array "mo:base/Array";
import HashMap "mo:base/HashMap";
import Iter "mo:base/Iter";
import Nat "mo:base/Nat";
import Principal "mo:base/Principal";
import Text "mo:base/Text";
import Time "mo:base/Time";
import List "mo:base/List";
import Hash "mo:base/Hash";
import Option "mo:base/Option";
import Bool "mo:base/Bool";
import Result "mo:base/Result";
import Buffer "mo:base/Buffer";
import Debug "mo:base/Debug";

persistent actor MyDrops {
  // Types
  public type DropId = Nat;
  public type UserId = Principal;
  public type TokenSymbol = Text;
  public type NetworkId = Text;

  public type TokenDrop = {
    id: DropId;
    name: Text;
    description: Text;
    tokenSymbol: TokenSymbol;
    network: NetworkId;
    totalSupply: Nat;
    price: ?Nat; // Optional price in network's native currency
    startTime: Int; // Timestamp in nanoseconds
    endTime: ?Int; // Optional end time
    websiteUrl: ?Text;
    imageUrl: ?Text;
    createdAt: Int;
    createdBy: Principal;
    isActive: Bool;
  };

  public type DropCreationRequest = {
    name: Text;
    description: Text;
    tokenSymbol: TokenSymbol;
    network: NetworkId;
    totalSupply: Nat;
    price: ?Nat;
    startTime: Int;
    endTime: ?Int;
    websiteUrl: ?Text;
    imageUrl: ?Text;
  };

  public type DropUpdateRequest = {
    name: ?Text;
    description: ?Text;
    price: ?Nat;
    startTime: ?Int;
    endTime: ?Int;
    websiteUrl: ?Text;
    imageUrl: ?Text;
    isActive: ?Bool;
  };

  public type NotificationPreference = {
    #all;
    #specific: [TokenSymbol];
    #specificNetworks: [NetworkId];
  };

  public type UserProfile = {
    userId: UserId;
    notificationPreference: NotificationPreference;
    emailNotifications: Bool;
    pushNotifications: Bool;
    email: ?Text;
    createdAt: Int;
    lastUpdated: Int;
  };

  public type UserProfileUpdateRequest = {
    notificationPreference: ?NotificationPreference;
    emailNotifications: ?Bool;
    pushNotifications: ?Bool;
    email: ?Text;
  };

  public type Notification = {
    id: Nat;
    userId: UserId;
    dropId: DropId;
    title: Text;
    message: Text;
    createdAt: Int;
    isRead: Bool;
  };

  public type NotificationResponse = {
    notifications: [Notification];
    totalUnread: Nat;
  };

  public type Error = {
    #NotFound;
    #AlreadyExists;
    #NotAuthorized;
    #InvalidInput;
    #SystemError;
  };

  // Custom hash function for Nat values
  private func natHash(n: Nat): Hash.Hash {
    Text.hash(Nat.toText(n))
  };

  // State variables
  private var nextDropId : Nat = 0;
  private var nextNotificationId : Nat = 0;

  // Stable storage for upgrades
  private var dropsEntries : [(DropId, TokenDrop)] = [];
  private var userProfilesEntries : [(UserId, UserProfile)] = [];
  private var userSubscriptionsEntries : [(UserId, [DropId])] = [];
  private var notificationsEntries : [(Nat, Notification)] = [];

  // In-memory storage
  private transient var drops = HashMap.HashMap<DropId, TokenDrop>(10, Nat.equal, natHash);
  private transient var userProfiles = HashMap.HashMap<UserId, UserProfile>(10, Principal.equal, Principal.hash);
  private transient var userSubscriptions = HashMap.HashMap<UserId, List.List<DropId>>(10, Principal.equal, Principal.hash);
  private transient var notifications = HashMap.HashMap<Nat, Notification>(10, Nat.equal, natHash);

  // Initialize from stable storage during upgrades
  system func preupgrade() {
    dropsEntries := Iter.toArray(drops.entries());
    userProfilesEntries := Iter.toArray(userProfiles.entries());
    
    userSubscriptionsEntries := Array.map<(UserId, List.List<DropId>), (UserId, [DropId])>(
      Iter.toArray(userSubscriptions.entries()),
      func((p, l)) { (p, List.toArray(l)) }
    );

    notificationsEntries := Iter.toArray(notifications.entries());
  };

  system func postupgrade() {
    for ((id, drop) in dropsEntries.vals()) {
      drops.put(id, drop);
    };
    dropsEntries := [];

    for ((userId, profile) in userProfilesEntries.vals()) {
      userProfiles.put(userId, profile);
    };
    userProfilesEntries := [];

    for ((userId, dropIds) in userSubscriptionsEntries.vals()) {
      userSubscriptions.put(userId, List.fromArray(dropIds));
    };
    userSubscriptionsEntries := [];

    for ((id, notification) in notificationsEntries.vals()) {
      notifications.put(id, notification);
    };
    notificationsEntries := [];
  };

  // Create a new token drop
  public shared(msg) func createDrop(request: DropCreationRequest) : async Result.Result<DropId, Error> {
    let creator = msg.caller;
    
    let drop : TokenDrop = {
      id = nextDropId;
      name = request.name;
      description = request.description;
      tokenSymbol = request.tokenSymbol;
      network = request.network;
      totalSupply = request.totalSupply;
      price = request.price;
      startTime = request.startTime;
      endTime = request.endTime;
      websiteUrl = request.websiteUrl;
      imageUrl = request.imageUrl;
      createdAt = Time.now();
      createdBy = creator;
      isActive = true;
    };

    drops.put(nextDropId, drop);
    let dropId = nextDropId;
    nextDropId += 1;
    
    // Notify users who are subscribed to this token or network
    ignore _notifyInterestedUsers(drop);
    
    return #ok(dropId);
  };

  // Update an existing token drop
  public shared(msg) func updateDrop(dropId: DropId, request: DropUpdateRequest) : async Result.Result<(), Error> {
    let caller = msg.caller;
    
    switch (drops.get(dropId)) {
      case null { return #err(#NotFound) };
      case (?existingDrop) {
        if (existingDrop.createdBy != caller) {
          return #err(#NotAuthorized);
        };
        
        let updatedDrop : TokenDrop = {
          id = existingDrop.id;
          name = Option.get(request.name, existingDrop.name);
          description = Option.get(request.description, existingDrop.description);
          tokenSymbol = existingDrop.tokenSymbol;
          network = existingDrop.network;
          totalSupply = existingDrop.totalSupply;
          price = switch (request.price) {
            case null { existingDrop.price };
            case (?p) { ?p };
          };
          startTime = Option.get(request.startTime, existingDrop.startTime);
          endTime = switch (request.endTime) {
            case null { existingDrop.endTime };
            case (?e) { ?e };
          };
          websiteUrl = switch (request.websiteUrl) {
            case null { existingDrop.websiteUrl };
            case (?url) { ?url };
          };
          imageUrl = switch (request.imageUrl) {
            case null { existingDrop.imageUrl };
            case (?url) { ?url };
          };
          createdAt = existingDrop.createdAt;
          createdBy = existingDrop.createdBy;
          isActive = Option.get(request.isActive, existingDrop.isActive);
        };
        
        drops.put(dropId, updatedDrop);
        
        // If the drop was activated, notify interested users
        if (Option.get(request.isActive, false) and not existingDrop.isActive) {
          ignore _notifyInterestedUsers(updatedDrop);
        };
        
        return #ok();
      };
    };
  };

  // Get drop by ID
  public query func getDrop(dropId: DropId) : async Result.Result<TokenDrop, Error> {
    switch (drops.get(dropId)) {
      case null { #err(#NotFound) };
      case (?drop) { #ok(drop) };
    };
  };

  // Get all active drops
  public query func getActiveDrops() : async [TokenDrop] {
    let activeDrops = Iter.toArray(
      Iter.filter(
        drops.vals(),
        func(drop: TokenDrop) : Bool {
          drop.isActive and drop.startTime <= Time.now() and 
          (Option.isNull(drop.endTime) or Option.get(drop.endTime, 0) > Time.now())
        }
      )
    );
    
    return activeDrops;
  };

  // Get upcoming drops (not started yet)
  public query func getUpcomingDrops() : async [TokenDrop] {
    let upcomingDrops = Iter.toArray(
      Iter.filter(
        drops.vals(),
        func(drop: TokenDrop) : Bool {
          drop.isActive and drop.startTime > Time.now()
        }
      )
    );
    
    return upcomingDrops;
  };

  // Get drops by network
  public query func getDropsByNetwork(network: NetworkId) : async [TokenDrop] {
    let networkDrops = Iter.toArray(
      Iter.filter(
        drops.vals(),
        func(drop: TokenDrop) : Bool {
          drop.isActive and drop.network == network
        }
      )
    );
    
    return networkDrops;
  };

  // Get drops by token symbol
  public query func getDropsByToken(tokenSymbol: TokenSymbol) : async [TokenDrop] {
    let tokenDrops = Iter.toArray(
      Iter.filter(
        drops.vals(),
        func(drop: TokenDrop) : Bool {
          drop.isActive and drop.tokenSymbol == tokenSymbol
        }
      )
    );
    
    return tokenDrops;
  };

  // User profile management
  public shared(msg) func createOrUpdateProfile(request: UserProfileUpdateRequest) : async Result.Result<(), Error> {
    let userId = msg.caller;
    let currentTime = Time.now();
    
    let profile = switch (userProfiles.get(userId)) {
      case null {
        // Create new profile
        {
          userId = userId;
          notificationPreference = Option.get(request.notificationPreference, #all);
          emailNotifications = Option.get(request.emailNotifications, true);
          pushNotifications = Option.get(request.pushNotifications, true);
          email = request.email;
          createdAt = currentTime;
          lastUpdated = currentTime;
        }
      };
      case (?existingProfile) {
        // Update existing profile
        {
          userId = existingProfile.userId;
          notificationPreference = Option.get(request.notificationPreference, existingProfile.notificationPreference);
          emailNotifications = Option.get(request.emailNotifications, existingProfile.emailNotifications);
          pushNotifications = Option.get(request.pushNotifications, existingProfile.pushNotifications);
          email = switch (request.email) {
            case null { existingProfile.email };
            case (?e) { ?e };
          };
          createdAt = existingProfile.createdAt;
          lastUpdated = currentTime;
        }
      };
    };
    
    userProfiles.put(userId, profile);
    return #ok();
  };

  // Get user profile
  public shared(msg) func getMyProfile() : async Result.Result<UserProfile, Error> {
    let userId = msg.caller;
    
    switch (userProfiles.get(userId)) {
      case null { #err(#NotFound) };
      case (?profile) { #ok(profile) };
    };
  };

  // Subscribe to a drop
  public shared(msg) func subscribeToDrop(dropId: DropId) : async Result.Result<(), Error> {
    let userId = msg.caller;
    
    switch (drops.get(dropId)) {
      case null { return #err(#NotFound) };
      case (?drop) {
        // Add drop to user's subscriptions
        let userDropsList = switch (userSubscriptions.get(userId)) {
          case null { List.nil<DropId>() };
          case (?list) { list };
        };
        
        // Check if already subscribed
        let exists = List.some<DropId>(userDropsList, func(id) { id == dropId });
        
        if (not exists) {
          userSubscriptions.put(userId, List.push(dropId, userDropsList));
          
          // Create notification for subscription
          let notification : Notification = {
            id = nextNotificationId;
            userId = userId;
            dropId = dropId;
            title = "Subscription Confirmed";
            message = "You are now subscribed to " # drop.name # " token drop notifications.";
            createdAt = Time.now();
            isRead = false;
          };
          
          notifications.put(nextNotificationId, notification);
          nextNotificationId += 1;
        };
        
        return #ok();
      };
    };
  };

  // Unsubscribe from a drop
  public shared(msg) func unsubscribeFromDrop(dropId: DropId) : async Result.Result<(), Error> {
    let userId = msg.caller;
    
    switch (userSubscriptions.get(userId)) {
      case null { return #err(#NotFound) };
      case (?list) {
        let updatedList = List.filter<DropId>(list, func(id) { id != dropId });
        userSubscriptions.put(userId, updatedList);
        return #ok();
      };
    };
  };

  // Get user's subscribed drops
  public shared(msg) func getMySubscriptions() : async [TokenDrop] {
    let userId = msg.caller;
    
    switch (userSubscriptions.get(userId)) {
      case null { [] };
      case (?dropIdsList) {
        let dropIds = List.toArray(dropIdsList);
        Array.mapFilter<DropId, TokenDrop>(
          dropIds,
          func(id) { drops.get(id) }
        )
      };
    };
  };

  // Get user's notifications
  public shared(msg) func getMyNotifications(markAsRead: Bool) : async NotificationResponse {
    let userId = msg.caller;
    
    let userNotifications = Iter.toArray(
      Iter.filter(
        notifications.vals(),
        func(notification: Notification) : Bool {
          notification.userId == userId
        }
      )
    );
    
    // Count unread notifications
    var unreadCount = 0;
    for (notification in userNotifications.vals()) {
      if (not notification.isRead) {
        unreadCount += 1;
        
        // Mark as read if requested
        if (markAsRead) {
          let updatedNotification : Notification = {
            id = notification.id;
            userId = notification.userId;
            dropId = notification.dropId;
            title = notification.title;
            message = notification.message;
            createdAt = notification.createdAt;
            isRead = true;
          };
          
          notifications.put(notification.id, updatedNotification);
        };
      };
    };
    
    return {
      notifications = userNotifications;
      totalUnread = unreadCount;
    };
  };

  // Mark notification as read
  public shared(msg) func markNotificationAsRead(notificationId: Nat) : async Result.Result<(), Error> {
    let userId = msg.caller;
    
    switch (notifications.get(notificationId)) {
      case null { return #err(#NotFound) };
      case (?notification) {
        if (notification.userId != userId) {
          return #err(#NotAuthorized);
        };
        
        let updatedNotification : Notification = {
          id = notification.id;
          userId = notification.userId;
          dropId = notification.dropId;
          title = notification.title;
          message = notification.message;
          createdAt = notification.createdAt;
          isRead = true;
        };
        
        notifications.put(notificationId, updatedNotification);
        return #ok();
      };
    };
  };

  // Private helper function to notify interested users about a drop
  private func _notifyInterestedUsers(drop: TokenDrop) : async () {
    for ((userId, profile) in userProfiles.entries()) {
      var shouldNotify = false;
      
      // Check notification preferences
      switch (profile.notificationPreference) {
        case (#all) { shouldNotify := true; };
        case (#specific(tokens)) {
          shouldNotify := Array.find<TokenSymbol>(tokens, func(token) { token == drop.tokenSymbol }) != null;
        };
        case (#specificNetworks(networks)) {
          shouldNotify := Array.find<NetworkId>(networks, func(network) { network == drop.network }) != null;
        };
      };
      
      if (shouldNotify) {
        let notification : Notification = {
          id = nextNotificationId;
          userId = userId;
          dropId = drop.id;
          title = "New Token Drop: " # drop.name;
          message = "A new token drop for " # drop.tokenSymbol # " on " # drop.network # " is now available. Check it out!";
          createdAt = Time.now();
          isRead = false;
        };
        
        notifications.put(nextNotificationId, notification);
        nextNotificationId += 1;
        
        // In a real application, we would also send email or push notifications here
      };
    };
  };
}
