class DocumentModel {
  String? id;
  String? name;
  bool? active;

  DocumentModel({
    this.id,
    this.name,
    this.active,
  });

  DocumentModel.fromJson(Map<String, dynamic> json) {
    id = json['id'];
    name = json['title'];
    active = json['active'];
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['id'] = id;
    data['title'] = name;
    data['active'] = active;
    return data;
  }
}

class VerifyDocumentModel {
  String? title;
  String? documentId;
  String? documentImage;
  String? status;
  String? rejectedReason;

  VerifyDocumentModel({
    required this.title,
     this.documentId,
     this.documentImage,
     this.status,
     this.rejectedReason,
  });

  VerifyDocumentModel.fromJson(Map<String, dynamic> json) {
    title = json['title'];
    documentId = json['documentId'];
    documentImage = json['documentImage'];
    status = json['status'];
    rejectedReason = json['rejectedReason'];
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['title'] = title;
    data['documentId'] = documentId;
    data['documentImage'] = documentImage;
    data['status'] = status;
    data['rejectedReason'] = rejectedReason;
    return data;
  }
}
