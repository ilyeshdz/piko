enum YapinWhoCanMessage { everyone, servers, friends }

enum YapinWhoCanFriendRequest { everyone, mutual, friendsOfFriends, nobody }

enum YapinWhoCanAddToGroups { friends, nobody }

enum YapinWhoCanComment { nobody, friends, everyone }

class YapinPrivacySettings {
  const YapinPrivacySettings({
    this.whoCanMessage = YapinWhoCanMessage.servers,
    this.whoCanFriendRequest = YapinWhoCanFriendRequest.everyone,
    this.whoCanAddToGroups = YapinWhoCanAddToGroups.friends,
    this.whoCanComment = YapinWhoCanComment.nobody,
    this.commentNotifications = true,
    this.readReceiptsEnabled = true,
  });

  final YapinWhoCanMessage whoCanMessage;
  final YapinWhoCanFriendRequest whoCanFriendRequest;
  final YapinWhoCanAddToGroups whoCanAddToGroups;
  final YapinWhoCanComment whoCanComment;
  final bool commentNotifications;
  final bool readReceiptsEnabled;

  YapinPrivacySettings copyWith({
    YapinWhoCanMessage? whoCanMessage,
    YapinWhoCanFriendRequest? whoCanFriendRequest,
    YapinWhoCanAddToGroups? whoCanAddToGroups,
    YapinWhoCanComment? whoCanComment,
    bool? commentNotifications,
    bool? readReceiptsEnabled,
  }) => YapinPrivacySettings(
    whoCanMessage: whoCanMessage ?? this.whoCanMessage,
    whoCanFriendRequest: whoCanFriendRequest ?? this.whoCanFriendRequest,
    whoCanAddToGroups: whoCanAddToGroups ?? this.whoCanAddToGroups,
    whoCanComment: whoCanComment ?? this.whoCanComment,
    commentNotifications: commentNotifications ?? this.commentNotifications,
    readReceiptsEnabled: readReceiptsEnabled ?? this.readReceiptsEnabled,
  );
}
