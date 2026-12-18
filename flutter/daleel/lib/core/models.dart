int? _i(dynamic v) => (v as num?)?.toInt();
double? _d(dynamic v) => (v as num?)?.toDouble();

class Lead {
  Lead.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        name = j['name'] as String,
        phone = j['phone'] as String?,
        email = j['email'] as String?,
        status = j['status'] as String,
        priority = j['priority'] as String,
        budget = _i(j['budget']),
        preferredLocation = j['preferred_location'] as String?,
        propertyType = j['property_type'] as String?,
        downPayment = _i(j['down_payment']),
        monthlyInstallment = _i(j['monthly_installment']),
        purchaseTimeline = j['purchase_timeline'] as String?,
        consentStatus = j['consent_status'] as String,
        optedOut = j['opted_out'] as bool,
        conversationSummary = j['conversation_summary'] as String?,
        nextSteps = j['next_steps'] as String?;
  final int id;
  final String name;
  final String? phone, email, preferredLocation, propertyType, purchaseTimeline, conversationSummary, nextSteps;
  final String status, priority, consentStatus;
  final int? budget, downPayment, monthlyInstallment;
  final bool optedOut;
}

class Property {
  Property.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        code = j['code'] as String,
        title = j['title'] as String,
        propertyType = j['property_type'] as String,
        location = j['location'] as String,
        areaSqm = _d(j['area_sqm']),
        bedrooms = _i(j['bedrooms']),
        price = _i(j['price']),
        availability = j['availability'] as String,
        deliveryDate = j['delivery_date'] as String?,
        paymentPlan = j['payment_plan'] as String?,
        description = j['description'] as String?;
  final int id;
  final String code, title, propertyType, location, availability;
  final double? areaSqm;
  final int? bedrooms, price;
  final String? deliveryDate, paymentPlan, description;
}

class Activity {
  Activity.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        type = j['type'] as String,
        description = j['description'] as String,
        actor = j['actor'] as String,
        createdAt = DateTime.parse(j['created_at'] as String);
  final int id;
  final String type, description, actor;
  final DateTime createdAt;
}

class Booking {
  Booking.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        leadId = j['lead_id'] as int,
        leadName = j['lead_name'] as String,
        propertyId = j['property_id'] as int,
        propertyTitle = j['property_title'] as String,
        start = DateTime.parse(j['start'] as String),
        end = DateTime.parse(j['end'] as String),
        status = j['status'] as String,
        cancelReason = j['cancel_reason'] as String?;
  final int id, leadId, propertyId;
  final String leadName, propertyTitle, status;
  final DateTime start, end;
  final String? cancelReason;
}

class Slot {
  Slot.fromJson(Map<String, dynamic> j)
      : start = DateTime.parse(j['start'] as String),
        available = j['available'] as bool,
        reason = j['reason'] as String?;
  final DateTime start;
  final bool available;
  final String? reason;
}

class Handoff {
  Handoff.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        leadId = _i(j['lead_id']),
        leadName = j['lead_name'] as String?,
        category = j['category'] as String,
        reason = j['reason'] as String,
        status = j['status'] as String,
        assignedTo = j['assigned_to'] as String?,
        createdAt = DateTime.parse(j['created_at'] as String),
        events = ((j['events'] ?? const []) as List)
            .map((e) => Activity.fromJson(e as Map<String, dynamic>))
            .toList();
  final int id;
  final int? leadId;
  final String? leadName, assignedTo;
  final String category, reason, status;
  final DateTime createdAt;
  final List<Activity> events;
}

class Crm {
  Crm.fromJson(Map<String, dynamic> j)
      : lead = Lead.fromJson(j['lead'] as Map<String, dynamic>),
        qualificationComplete = j['qualification_complete'] as bool,
        missing = (j['missing_qualification'] as List).cast<String>(),
        activities = (j['activities'] as List).map((e) => Activity.fromJson(e as Map<String, dynamic>)).toList(),
        bookings = (j['bookings'] as List).map((e) => Booking.fromJson(e as Map<String, dynamic>)).toList(),
        handoffs = (j['handoffs'] as List).map((e) => Handoff.fromJson(e as Map<String, dynamic>)).toList(),
        openHandoffStatus = j['open_handoff_status'] as String?;
  final Lead lead;
  final bool qualificationComplete;
  final List<String> missing;
  final List<Activity> activities;
  final List<Booking> bookings;
  final List<Handoff> handoffs;
  final String? openHandoffStatus;
}

class ChatCitation {
  ChatCitation.fromJson(Map<String, dynamic> json)
      : source = json['source'] as String,
        text = json['text'] as String;
  final String source;
  final String text;
}

class RagSource {
  RagSource.fromJson(Map<String, dynamic> json)
      : docId = json['doc_id'] as String,
        title = json['title'] as String? ?? '',
        version = json['version'] as String? ?? '',
        issueDate = json['issue_date'] as String? ?? '';

  final String docId, title, version, issueDate;
}

class RagAnswer {
  RagAnswer.fromJson(Map<String, dynamic> json)
      : status = json['status'] as String,
        reply = json['reply'] as String,
        reason = json['reason'] as String?,
        sources = ((json['sources'] ?? const []) as List)
            .map((item) => RagSource.fromJson(item as Map<String, dynamic>))
            .toList();

  final String status, reply;
  final String? reason;
  final List<RagSource> sources;
}

class ChatMessage {
  ChatMessage.fromJson(Map<String, dynamic> json)
      : id = json['id'] as int,
        role = json['role'] as String,
        text = json['text'] as String,
        citations = ((json['citations'] ?? const []) as List)
            .map((item) => ChatCitation.fromJson(item as Map<String, dynamic>))
            .toList(),
        moduleGaps = ((json['module_gaps'] ?? const []) as List).cast<String>(),
        createdAt = DateTime.parse(json['created_at'] as String);

  final int id;
  final String role, text;
  final List<ChatCitation> citations;
  final List<String> moduleGaps;
  final DateTime createdAt;
}

class Conversation {
  Conversation.fromJson(Map<String, dynamic> json)
      : id = json['id'] as int,
        leadId = json['lead_id'] as int,
        channel = json['channel'] as String,
        createdAt = DateTime.parse(json['created_at'] as String),
        messages = (json['messages'] as List)
            .map((item) => ChatMessage.fromJson(item as Map<String, dynamic>))
            .toList(),
        lead = Lead.fromJson(json['lead'] as Map<String, dynamic>);

  final int id, leadId;
  final String channel;
  final DateTime createdAt;
  final List<ChatMessage> messages;
  final Lead lead;
}

class PageResult<T> {
  PageResult(this.items, this.total);
  final List<T> items;
  final int total;
}

class CatalogProject {
  CatalogProject.fromJson(Map<String, dynamic> json)
      : id = json['id'] as String,
        code = json['code'] as String,
        nameAr = json['name_ar'] as String,
        developerAr = json['developer_ar'] as String,
        cityAr = json['city_ar'] as String,
        districtAr = json['district_ar'] as String,
        market = json['market'] as String,
        unitCount = (json['unit_count'] as num?)?.toInt() ?? 0,
        landCount = (json['land_count'] as num?)?.toInt() ?? 0,
        lat = (json['lat'] as num?)?.toDouble(),
        lng = (json['lng'] as num?)?.toDouble(),
        hasMasterplan = json['has_masterplan'] == 1 ||
            json['has_masterplan'] == true,
        hasLiveModel = json['has_live_model'] == 1 ||
            json['has_live_model'] == true;

  final String id, code, nameAr, developerAr, cityAr, districtAr, market;
  final int unitCount, landCount;
  final double? lat, lng;
  final bool hasMasterplan, hasLiveModel;
}

class CatalogUnit {
  CatalogUnit.fromJson(Map<String, dynamic> json)
      : id = json['id'] as String,
        code = json['code'] as String,
        unitTypeCode = json['unit_type_code'] as String,
        unitTypeName = json['unit_type_name'] as String? ?? '',
        phaseCode = json['phase_code'] as String? ?? '',
        phaseName = json['phase_name'] as String? ?? '',
        buildingCode = json['building_code'] as String? ?? '',
        projectId = json['project_id'] as String,
        projectCode = json['project_code'] as String? ?? '',
        projectName = json['project_name'] as String? ?? '',
        projectCity = json['project_city'] as String? ?? '',
        projectDistrict = json['project_district'] as String? ?? '',
        floor = (json['floor'] as num?)?.toInt(),
        areaM2 = (json['area_m2'] as num?)?.toDouble(),
        gardenM2 = (json['garden_m2'] as num?)?.toDouble(),
        view = json['view'] as String? ?? '',
        finishing = json['finishing'] as String? ?? '',
        deliveryDate = json['delivery_date'] as String?,
        status = json['status'] as String? ?? '',
        bathrooms = (json['bathrooms'] as num?)?.toInt(),
        priceEgp = (json['price_egp'] as num?)?.toInt(),
        photoUri = json['photo_uri'] as String?,
        landUse = json['land_use'] as String?,
        buildRatioPct = (json['build_ratio_pct'] as num?)?.toInt(),
        frontageM = (json['frontage_m'] as num?)?.toDouble(),
        streetWidthM = (json['street_width_m'] as num?)?.toDouble(),
        utilities = json['utilities'] as String?,
        papers = json['papers'] as String?,
        depositEgp = (json['deposit_egp'] as num?)?.toInt(),
        minMonths = (json['min_months'] as num?)?.toInt(),
        furnishing = json['furnishing'] as String?;

  final String id, code, unitTypeCode, unitTypeName, phaseCode, phaseName,
      buildingCode, projectId, projectCode, projectName, projectCity,
      projectDistrict, view, finishing, status;
  final String? deliveryDate, photoUri, landUse, utilities, papers, furnishing;
  final int? floor, bathrooms, priceEgp, buildRatioPct, depositEgp, minMonths;
  final double? areaM2, gardenM2, frontageM, streetWidthM;
}
