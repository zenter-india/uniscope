/// Shared picklists for profile-related forms (EditProfileScreen, the
/// aspirant onboarding wizard, and any future mentor onboarding wizard) —
/// kept in one place so the two flows never drift apart.
library;

const kGenders = ['Male', 'Female', 'Other'];

// Mentors are current medical students or alumni — never practicing doctors
// — so these are guidance topics an aspirant would ask about, not clinical
// specialties.
const kGuidanceAreas = [
  'NEET Preparation',
  'MBBS Academics',
  'Campus & Hostel Life',
  'College Selection & Counseling',
  'PG / NEET-PG Prep',
  'Research & Publications',
  'Rural / Government Posting',
  'Extracurriculars & MBBS Life',
  'Other',
];

const kLanguageOptions = [
  'English',
  'Hindi',
  'Tamil',
  'Telugu',
  'Kannada',
  'Malayalam',
  'Bengali',
  'Marathi',
  'Gujarati',
  'Punjabi',
  'Others',
];

// Merged with the degree-stage picklist (also used as-is for a mentor's
// "Degree" field) so "what stage are you at" is answered by one list,
// matching the web enrollment form's Current qualification field.
const kQualifications = [
  'Higher Secondary (12th)',
  'UG',
  'PG',
  'MD/MS',
  'DNB',
  'Diploma',
  'Doctorate',
  'DM/MCh',
  'Others',
];

/// Ported 1:1 from web/lib/options.ts INDIAN_STATES — kept in sync manually.
const kIndianStates = [
  'Andaman and Nicobar Islands',
  'Andhra Pradesh',
  'Arunachal Pradesh',
  'Assam',
  'Bihar',
  'Chandigarh',
  'Chhattisgarh',
  'Dadra and Nagar Haveli and Daman and Diu',
  'Delhi',
  'Goa',
  'Gujarat',
  'Haryana',
  'Himachal Pradesh',
  'Jammu and Kashmir',
  'Jharkhand',
  'Karnataka',
  'Kerala',
  'Ladakh',
  'Lakshadweep',
  'Madhya Pradesh',
  'Maharashtra',
  'Manipur',
  'Meghalaya',
  'Mizoram',
  'Nagaland',
  'Odisha',
  'Puducherry',
  'Punjab',
  'Rajasthan',
  'Sikkim',
  'Tamil Nadu',
  'Telangana',
  'Tripura',
  'Uttar Pradesh',
  'Uttarakhand',
  'West Bengal',
  'Other',
];

/// Ported 1:1 from web/lib/options.ts STATE_DISTRICTS — every state/UT's own
/// districts, keyed by the exact string in kIndianStates. 'Other' is appended
/// at render time (not stored here), same as the web form.
const kStateDistricts = <String, List<String>>{
  'Andaman and Nicobar Islands': [
    'Nicobar',
    'North and Middle Andaman',
    'South Andaman',
  ],
  'Andhra Pradesh': [
    'Alluri Sitharama Raju',
    'Anakapalli',
    'Anantapur',
    'Annamayya',
    'Bapatla',
    'Chittoor',
    'East Godavari',
    'Eluru',
    'Guntur',
    'Kakinada',
    'Konaseema',
    'Krishna',
    'Kurnool',
    'Nandyal',
    'NTR',
    'Palnadu',
    'Parvathipuram Manyam',
    'Prakasam',
    'Sri Sathya Sai',
    'Srikakulam',
    'Tirupati',
    'Visakhapatnam',
    'Vizianagaram',
    'West Godavari',
    'YSR Kadapa',
    'Nellore',
  ],
  'Arunachal Pradesh': [
    'Anjaw',
    'Changlang',
    'Dibang Valley',
    'East Kameng',
    'East Siang',
    'Kamle',
    'Kra Daadi',
    'Kurung Kumey',
    'Lepa Rada',
    'Lohit',
    'Longding',
    'Lower Dibang Valley',
    'Lower Siang',
    'Lower Subansiri',
    'Namsai',
    'Pakke-Kessang',
    'Papum Pare',
    'Shi Yomi',
    'Siang',
    'Tawang',
    'Tirap',
    'Upper Siang',
    'Upper Subansiri',
    'West Kameng',
    'West Siang',
  ],
  'Assam': [
    'Baksa',
    'Barpeta',
    'Biswanath',
    'Bongaigaon',
    'Cachar',
    'Charaideo',
    'Chirang',
    'Darrang',
    'Dhemaji',
    'Dhubri',
    'Dibrugarh',
    'Dima Hasao',
    'Goalpara',
    'Golaghat',
    'Hailakandi',
    'Hojai',
    'Jorhat',
    'Kamrup',
    'Kamrup Metropolitan',
    'Karbi Anglong',
    'Karimganj',
    'Kokrajhar',
    'Lakhimpur',
    'Majuli',
    'Morigaon',
    'Nagaon',
    'Nalbari',
    'Sivasagar',
    'Sonitpur',
    'South Salmara-Mankachar',
    'Tinsukia',
    'Udalguri',
    'West Karbi Anglong',
  ],
  'Bihar': [
    'Araria',
    'Arwal',
    'Aurangabad',
    'Banka',
    'Begusarai',
    'Bhagalpur',
    'Bhojpur',
    'Buxar',
    'Darbhanga',
    'East Champaran',
    'Gaya',
    'Gopalganj',
    'Jamui',
    'Jehanabad',
    'Kaimur',
    'Katihar',
    'Khagaria',
    'Kishanganj',
    'Lakhisarai',
    'Madhepura',
    'Madhubani',
    'Munger',
    'Muzaffarpur',
    'Nalanda',
    'Nawada',
    'Patna',
    'Purnia',
    'Rohtas',
    'Saharsa',
    'Samastipur',
    'Saran',
    'Sheikhpura',
    'Sheohar',
    'Sitamarhi',
    'Siwan',
    'Supaul',
    'Vaishali',
    'West Champaran',
  ],
  'Chandigarh': ['Chandigarh'],
  'Chhattisgarh': [
    'Balod',
    'Baloda Bazar',
    'Balrampur',
    'Bastar',
    'Bemetara',
    'Bijapur',
    'Bilaspur',
    'Dantewada',
    'Dhamtari',
    'Durg',
    'Gariaband',
    'Gaurela-Pendra-Marwahi',
    'Janjgir-Champa',
    'Jashpur',
    'Kabirdham',
    'Kanker',
    'Khairagarh-Chhuikhadan-Gandai',
    'Kondagaon',
    'Korba',
    'Koriya',
    'Mahasamund',
    'Manendragarh-Chirmiri-Bharatpur',
    'Mohla-Manpur-Ambagarh Chowki',
    'Mungeli',
    'Narayanpur',
    'Raigarh',
    'Raipur',
    'Rajnandgaon',
    'Sakti',
    'Sarangarh-Bilaigarh',
    'Sukma',
    'Surajpur',
    'Surguja',
  ],
  'Dadra and Nagar Haveli and Daman and Diu': [
    'Dadra and Nagar Haveli',
    'Daman',
    'Diu',
  ],
  'Delhi': [
    'Central Delhi',
    'East Delhi',
    'New Delhi',
    'North Delhi',
    'North East Delhi',
    'North West Delhi',
    'Shahdara',
    'South Delhi',
    'South East Delhi',
    'South West Delhi',
    'West Delhi',
  ],
  'Goa': ['North Goa', 'South Goa'],
  'Gujarat': [
    'Ahmedabad',
    'Amreli',
    'Anand',
    'Aravalli',
    'Banaskantha',
    'Bharuch',
    'Bhavnagar',
    'Botad',
    'Chhota Udepur',
    'Dahod',
    'Dang',
    'Devbhoomi Dwarka',
    'Gandhinagar',
    'Gir Somnath',
    'Jamnagar',
    'Junagadh',
    'Kheda',
    'Kutch',
    'Mahisagar',
    'Mehsana',
    'Morbi',
    'Narmada',
    'Navsari',
    'Panchmahal',
    'Patan',
    'Porbandar',
    'Rajkot',
    'Sabarkantha',
    'Surat',
    'Surendranagar',
    'Tapi',
    'Vadodara',
    'Valsad',
  ],
  'Haryana': [
    'Ambala',
    'Bhiwani',
    'Charkhi Dadri',
    'Faridabad',
    'Fatehabad',
    'Gurugram',
    'Hisar',
    'Jhajjar',
    'Jind',
    'Kaithal',
    'Karnal',
    'Kurukshetra',
    'Mahendragarh',
    'Nuh',
    'Palwal',
    'Panchkula',
    'Panipat',
    'Rewari',
    'Rohtak',
    'Sirsa',
    'Sonipat',
    'Yamunanagar',
  ],
  'Himachal Pradesh': [
    'Bilaspur',
    'Chamba',
    'Hamirpur',
    'Kangra',
    'Kinnaur',
    'Kullu',
    'Lahaul and Spiti',
    'Mandi',
    'Shimla',
    'Sirmaur',
    'Solan',
    'Una',
  ],
  'Jammu and Kashmir': [
    'Anantnag',
    'Bandipora',
    'Baramulla',
    'Budgam',
    'Doda',
    'Ganderbal',
    'Jammu',
    'Kathua',
    'Kishtwar',
    'Kulgam',
    'Kupwara',
    'Poonch',
    'Pulwama',
    'Rajouri',
    'Ramban',
    'Reasi',
    'Samba',
    'Shopian',
    'Srinagar',
    'Udhampur',
  ],
  'Jharkhand': [
    'Bokaro',
    'Chatra',
    'Deoghar',
    'Dhanbad',
    'Dumka',
    'East Singhbhum',
    'Garhwa',
    'Giridih',
    'Godda',
    'Gumla',
    'Hazaribagh',
    'Jamtara',
    'Khunti',
    'Koderma',
    'Latehar',
    'Lohardaga',
    'Pakur',
    'Palamu',
    'Ramgarh',
    'Ranchi',
    'Sahebganj',
    'Seraikela Kharsawan',
    'Simdega',
    'West Singhbhum',
  ],
  'Karnataka': [
    'Bagalkot',
    'Ballari',
    'Belagavi',
    'Bengaluru Rural',
    'Bengaluru Urban',
    'Bidar',
    'Chamarajanagar',
    'Chikballapur',
    'Chikkamagaluru',
    'Chitradurga',
    'Dakshina Kannada',
    'Davanagere',
    'Dharwad',
    'Gadag',
    'Hassan',
    'Haveri',
    'Kalaburagi',
    'Kodagu',
    'Kolar',
    'Koppal',
    'Mandya',
    'Mysuru',
    'Raichur',
    'Ramanagara',
    'Shivamogga',
    'Tumakuru',
    'Udupi',
    'Uttara Kannada',
    'Vijayanagara',
    'Vijayapura',
    'Yadgir',
  ],
  'Kerala': [
    'Alappuzha',
    'Ernakulam',
    'Idukki',
    'Kannur',
    'Kasaragod',
    'Kollam',
    'Kottayam',
    'Kozhikode',
    'Malappuram',
    'Palakkad',
    'Pathanamthitta',
    'Thiruvananthapuram',
    'Thrissur',
    'Wayanad',
  ],
  'Ladakh': ['Kargil', 'Leh'],
  'Lakshadweep': ['Lakshadweep'],
  'Madhya Pradesh': [
    'Agar Malwa',
    'Alirajpur',
    'Anuppur',
    'Ashoknagar',
    'Balaghat',
    'Barwani',
    'Betul',
    'Bhind',
    'Bhopal',
    'Burhanpur',
    'Chhatarpur',
    'Chhindwara',
    'Damoh',
    'Datia',
    'Dewas',
    'Dhar',
    'Dindori',
    'Guna',
    'Gwalior',
    'Harda',
    'Hoshangabad (Narmadapuram)',
    'Indore',
    'Jabalpur',
    'Jhabua',
    'Katni',
    'Khandwa',
    'Khargone',
    'Maihar',
    'Mandla',
    'Mandsaur',
    'Morena',
    'Narsinghpur',
    'Neemuch',
    'Niwari',
    'Pandhurna',
    'Panna',
    'Raisen',
    'Rajgarh',
    'Ratlam',
    'Rewa',
    'Sagar',
    'Satna',
    'Sehore',
    'Seoni',
    'Shahdol',
    'Shajapur',
    'Sheopur',
    'Shivpuri',
    'Sidhi',
    'Singrauli',
    'Tikamgarh',
    'Ujjain',
    'Umaria',
    'Vidisha',
  ],
  'Maharashtra': [
    'Ahmednagar',
    'Akola',
    'Amravati',
    'Chhatrapati Sambhajinagar',
    'Beed',
    'Bhandara',
    'Buldhana',
    'Chandrapur',
    'Dharashiv',
    'Dhule',
    'Gadchiroli',
    'Gondia',
    'Hingoli',
    'Jalgaon',
    'Jalna',
    'Kolhapur',
    'Latur',
    'Mumbai City',
    'Mumbai Suburban',
    'Nagpur',
    'Nanded',
    'Nandurbar',
    'Nashik',
    'Palghar',
    'Parbhani',
    'Pune',
    'Raigad',
    'Ratnagiri',
    'Sangli',
    'Satara',
    'Sindhudurg',
    'Solapur',
    'Thane',
    'Wardha',
    'Washim',
    'Yavatmal',
  ],
  'Manipur': [
    'Bishnupur',
    'Chandel',
    'Churachandpur',
    'Imphal East',
    'Imphal West',
    'Jiribam',
    'Kakching',
    'Kamjong',
    'Kangpokpi',
    'Noney',
    'Pherzawl',
    'Senapati',
    'Tamenglong',
    'Tengnoupal',
    'Thoubal',
    'Ukhrul',
  ],
  'Meghalaya': [
    'East Garo Hills',
    'East Jaintia Hills',
    'East Khasi Hills',
    'Eastern West Khasi Hills',
    'North Garo Hills',
    'Ri Bhoi',
    'South Garo Hills',
    'South West Garo Hills',
    'South West Khasi Hills',
    'West Garo Hills',
    'West Jaintia Hills',
    'West Khasi Hills',
  ],
  'Mizoram': [
    'Aizawl',
    'Champhai',
    'Hnahthial',
    'Khawzawl',
    'Kolasib',
    'Lawngtlai',
    'Lunglei',
    'Mamit',
    'Saiha',
    'Saitual',
    'Serchhip',
  ],
  'Nagaland': [
    'Chumoukedima',
    'Dimapur',
    'Kiphire',
    'Kohima',
    'Longleng',
    'Mokokchung',
    'Mon',
    'Niuland',
    'Noklak',
    'Peren',
    'Phek',
    'Shamator',
    'Tseminyu',
    'Tuensang',
    'Wokha',
    'Zunheboto',
  ],
  'Odisha': [
    'Angul',
    'Balangir',
    'Balasore',
    'Bargarh',
    'Bhadrak',
    'Boudh',
    'Cuttack',
    'Deogarh',
    'Dhenkanal',
    'Gajapati',
    'Ganjam',
    'Jagatsinghpur',
    'Jajpur',
    'Jharsuguda',
    'Kalahandi',
    'Kandhamal',
    'Kendrapara',
    'Kendujhar',
    'Khordha',
    'Koraput',
    'Malkangiri',
    'Mayurbhanj',
    'Nabarangpur',
    'Nayagarh',
    'Nuapada',
    'Puri',
    'Rayagada',
    'Sambalpur',
    'Subarnapur',
    'Sundargarh',
  ],
  'Puducherry': ['Karaikal', 'Mahe', 'Puducherry', 'Yanam'],
  'Punjab': [
    'Amritsar',
    'Barnala',
    'Bathinda',
    'Faridkot',
    'Fatehgarh Sahib',
    'Fazilka',
    'Ferozepur',
    'Gurdaspur',
    'Hoshiarpur',
    'Jalandhar',
    'Kapurthala',
    'Ludhiana',
    'Malerkotla',
    'Mansa',
    'Moga',
    'Muktsar',
    'Pathankot',
    'Patiala',
    'Rupnagar',
    'SAS Nagar (Mohali)',
    'Shaheed Bhagat Singh Nagar',
    'Sangrur',
    'Tarn Taran',
  ],
  'Rajasthan': [
    'Ajmer',
    'Alwar',
    'Banswara',
    'Baran',
    'Barmer',
    'Bharatpur',
    'Bhilwara',
    'Bikaner',
    'Bundi',
    'Chittorgarh',
    'Churu',
    'Dausa',
    'Dholpur',
    'Dungarpur',
    'Hanumangarh',
    'Jaipur',
    'Jaisalmer',
    'Jalore',
    'Jhalawar',
    'Jhunjhunu',
    'Jodhpur',
    'Karauli',
    'Kota',
    'Nagaur',
    'Pali',
    'Pratapgarh',
    'Rajsamand',
    'Sawai Madhopur',
    'Sikar',
    'Sirohi',
    'Sri Ganganagar',
    'Tonk',
    'Udaipur',
  ],
  'Sikkim': [
    'East Sikkim',
    'North Sikkim',
    'Pakyong',
    'Soreng',
    'South Sikkim',
    'West Sikkim',
  ],
  'Tamil Nadu': [
    'Ariyalur',
    'Chengalpattu',
    'Chennai',
    'Coimbatore',
    'Cuddalore',
    'Dharmapuri',
    'Dindigul',
    'Erode',
    'Kallakurichi',
    'Kancheepuram',
    'Kanyakumari',
    'Karur',
    'Krishnagiri',
    'Madurai',
    'Mayiladuthurai',
    'Nagapattinam',
    'Namakkal',
    'Nilgiris',
    'Perambalur',
    'Pudukkottai',
    'Ramanathapuram',
    'Ranipet',
    'Salem',
    'Sivaganga',
    'Tenkasi',
    'Thanjavur',
    'Theni',
    'Thoothukudi',
    'Tiruchirappalli',
    'Tirunelveli',
    'Tirupathur',
    'Tiruppur',
    'Tiruvallur',
    'Tiruvannamalai',
    'Tiruvarur',
    'Vellore',
    'Viluppuram',
    'Virudhunagar',
  ],
  'Telangana': [
    'Adilabad',
    'Bhadradri Kothagudem',
    'Hanamkonda',
    'Hyderabad',
    'Jagtial',
    'Jangaon',
    'Jayashankar Bhupalpally',
    'Jogulamba Gadwal',
    'Kamareddy',
    'Karimnagar',
    'Khammam',
    'Komaram Bheem Asifabad',
    'Mahabubabad',
    'Mahabubnagar',
    'Mancherial',
    'Medak',
    'Medchal-Malkajgiri',
    'Mulugu',
    'Nagarkurnool',
    'Nalgonda',
    'Narayanpet',
    'Nirmal',
    'Nizamabad',
    'Peddapalli',
    'Rajanna Sircilla',
    'Rangareddy',
    'Sangareddy',
    'Siddipet',
    'Suryapet',
    'Vikarabad',
    'Wanaparthy',
    'Warangal',
    'Yadadri Bhuvanagiri',
  ],
  'Tripura': [
    'Dhalai',
    'Gomati',
    'Khowai',
    'North Tripura',
    'Sepahijala',
    'South Tripura',
    'Unakoti',
    'West Tripura',
  ],
  'Uttar Pradesh': [
    'Agra',
    'Aligarh',
    'Ambedkar Nagar',
    'Amethi',
    'Amroha',
    'Auraiya',
    'Ayodhya',
    'Azamgarh',
    'Baghpat',
    'Bahraich',
    'Ballia',
    'Balrampur',
    'Banda',
    'Barabanki',
    'Bareilly',
    'Basti',
    'Bhadohi',
    'Bijnor',
    'Budaun',
    'Bulandshahr',
    'Chandauli',
    'Chitrakoot',
    'Deoria',
    'Etah',
    'Etawah',
    'Farrukhabad',
    'Fatehpur',
    'Firozabad',
    'Gautam Buddha Nagar',
    'Ghaziabad',
    'Ghazipur',
    'Gonda',
    'Gorakhpur',
    'Hamirpur',
    'Hapur',
    'Hardoi',
    'Hathras',
    'Jalaun',
    'Jaunpur',
    'Jhansi',
    'Kannauj',
    'Kanpur Dehat',
    'Kanpur Nagar',
    'Kasganj',
    'Kaushambi',
    'Lakhimpur Kheri',
    'Kushinagar',
    'Lalitpur',
    'Lucknow',
    'Maharajganj',
    'Mahoba',
    'Mainpuri',
    'Mathura',
    'Mau',
    'Meerut',
    'Mirzapur',
    'Moradabad',
    'Muzaffarnagar',
    'Pilibhit',
    'Pratapgarh',
    'Prayagraj',
    'Raebareli',
    'Rampur',
    'Saharanpur',
    'Sambhal',
    'Sant Kabir Nagar',
    'Shahjahanpur',
    'Shamli',
    'Shravasti',
    'Siddharthnagar',
    'Sitapur',
    'Sonbhadra',
    'Sultanpur',
    'Unnao',
    'Varanasi',
  ],
  'Uttarakhand': [
    'Almora',
    'Bageshwar',
    'Chamoli',
    'Champawat',
    'Dehradun',
    'Haridwar',
    'Nainital',
    'Pauri Garhwal',
    'Pithoragarh',
    'Rudraprayag',
    'Tehri Garhwal',
    'Udham Singh Nagar',
    'Uttarkashi',
  ],
  'West Bengal': [
    'Alipurduar',
    'Bankura',
    'Birbhum',
    'Cooch Behar',
    'Dakshin Dinajpur',
    'Darjeeling',
    'Hooghly',
    'Howrah',
    'Jalpaiguri',
    'Jhargram',
    'Kalimpong',
    'Kolkata',
    'Malda',
    'Murshidabad',
    'Nadia',
    'North 24 Parganas',
    'Paschim Bardhaman',
    'Paschim Medinipur',
    'Purba Bardhaman',
    'Purba Medinipur',
    'Purulia',
    'South 24 Parganas',
    'Uttar Dinajpur',
  ],
};

const kGoalOptions = [
  'NEET',
  'AIIMS',
  'JIPMER',
  'Government College',
  'Private College',
  'Study Abroad',
];

const kMentorshipTimings = [
  'Weekday mornings',
  'Weekday evenings',
  'Weekends',
  'Flexible / Anytime',
];

// Time-of-day slots — shared shape for the aspirant's "when do you want to
// talk" preference and the mentor's "when am I generally free" availability,
// picked once at onboarding (or edited later). Six uniform 4-hour blocks
// covering the full day — this is the granularity actually *stored* per
// mentor; the call-request sheet splits a picked block into individual
// 30-minute slots at booking time instead of this picklist itself carrying
// 48 options (see call_time_windows.dart's halfHourSlotsInWindow). This
// diverges from the web enrollment form's TIME_SLOTS (still 4 uneven
// windows, web/lib/options.ts), which was previously kept in sync with this
// list; web hasn't been updated to match as part of this change.
const kTimeSlots = [
  'Late Night (12 AM - 4 AM)',
  'Early Morning (4 AM - 8 AM)',
  'Morning (8 AM - 12 PM)',
  'Afternoon (12 PM - 4 PM)',
  'Evening (4 PM - 8 PM)',
  'Night (8 PM - 12 AM)',
];

// UserProfile.stream — a mentor's college field of study, or an aspirant's
// field of interest (used to recommend relevant mentors). Same list either
// way since Uniscope spans every academic field now, not just medical;
// "Others" goes with a free-text field in the UI.
const kStreamOptions = [
  'Medical',
  'Dental',
  'Engineering',
  'Arts & Humanities',
  'Commerce & Business',
  'Law',
  'Design',
  'Others',
];

// Mentor's "Degree" field options depend on stream — mirrors
// web/lib/options.ts DEGREES / DEGREES_BY_STREAM / DEFAULT_NON_MEDICAL_DEGREES
// exactly. Medical keeps the full qualification list minus "Higher Secondary
// (12th)" (not a real degree for a mentor); Dental and Engineering get their
// own degree names; every other stream falls back to a generic UG/PG list.
// Medical's undergraduate degree is specifically "MBBS", not the generic
// "UG" every other stream uses (web commit "Rename Medical UG degree/
// qualification to MBBS") — `University.levels` still stores the plain
// "UG" tag, so any level-scoped college lookup translates MBBS→UG.
const kMedicalDegrees = [
  'MBBS',
  'PG',
  'MD/MS',
  'DNB',
  'Diploma',
  'Doctorate',
  'DM/MCh',
  'Others',
];
const kDegreesByStream = <String, List<String>>{
  'Dental': ['BDS', 'MDS', 'Doctorate', 'Others'],
  'Engineering': ['B.Tech/B.E', 'M.Tech/M.E', 'Diploma', 'Doctorate', 'Others'],
};
const kDefaultNonMedicalDegrees = ['UG', 'PG', 'Doctorate', 'Others'];

List<String> degreesForStream(String? stream) {
  if (stream == 'Medical') return kMedicalDegrees;
  return kDegreesByStream[stream] ?? kDefaultNonMedicalDegrees;
}

// ── Degrees typed under "Others" ────────────────────────────────────────────
// A degree/course someone types under "Others" is sent to an admin; once
// approved it is offered as a normal chip (just before "Others") in that
// stream's degree picker for everyone. Picking such a chip is stored exactly
// like typing it under "Others" (degree = 'Others' + the name as the typed
// text), so every downstream rule — college search, specialization — behaves
// the same as for any other "Others" degree.

/// Streams whose degree list is shared (everything except the free-typed
/// "Others" stream). Matches the backend's accepted streams.
const kCustomDegreeStreams = {
  'Medical',
  'Dental',
  'Engineering',
  'Arts & Humanities',
  'Commerce & Business',
  'Law',
  'Design',
};

/// [base] degree chips with the admin-[approved] custom degrees slotted in
/// just before "Others". Approved names already in [base] (any casing) are
/// dropped so nothing shows twice.
List<String> degreeChipOptions(List<String> base, List<String> approved) {
  final known = {for (final d in base) d.toLowerCase()};
  final extras = <String>[];
  for (final name in approved) {
    if (known.add(name.toLowerCase())) extras.add(name);
  }
  if (extras.isEmpty) return base;
  final at = base.indexOf('Others');
  return at == -1
      ? [...base, ...extras]
      : [...base.sublist(0, at), ...extras, ...base.sublist(at)];
}

/// The approved custom degree [value] refers to (matched ignoring case), or
/// null when it isn't one. [base] names never count as custom.
String? approvedDegreeMatching(
  String value,
  List<String> base,
  List<String> approved,
) {
  final key = value.trim().toLowerCase();
  if (key.isEmpty) return null;
  if (base.any((d) => d.toLowerCase() == key)) return null;
  for (final name in approved) {
    if (name.toLowerCase() == key) return name;
  }
  return null;
}

/// Whether the specialization a mentor settled on for their college should be
/// sent to an admin so it is added to that college's own list.
///
/// True when it is not already on [collegeList] (the specializations the picked
/// college is recorded with for this degree) — whether the mentor typed it under
/// "Not listed here" or picked it from the wider list of the degree. For a
/// brand-new college that list is empty, so whatever they choose is suggested.
/// Needs a real college ([universityId]) and a curated [degreeKey] to attach it
/// to; the plain free-text case and non-curated degrees have no college list.
bool shouldSuggestCollegeSpecialization({
  required String? specialization,
  required String? universityId,
  required String? degreeKey,
  required List<String> collegeList,
}) {
  final name = (specialization ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
  if (name.length < 2 || name.length > 100) return false;
  if (universityId == null || universityId.isEmpty) return false;
  if (degreeKey == null || degreeKey.isEmpty) return false;
  if (!_degreeNamePattern.hasMatch(name)) return false;
  final key = name.toLowerCase();
  if (key == 'other' || key == 'others') return false;
  return !collegeList.any((s) => s.trim().toLowerCase() == key);
}

/// Letters (any script), digits, spaces and the punctuation real degree names
/// use — kept identical to the backend's accepted pattern so a submission is
/// never bounced with a 400.
final _degreeNamePattern = RegExp(r"^[\p{L}\p{N} .,&()'/+-]+$", unicode: true);

/// Whether [text], typed under "Others" for [stream], is a degree worth
/// sending to an admin: a plausible name, and not already one of the chips
/// (built-in or approved). [stream] is one of the shared streams, or "Others"
/// when the person typed a stream of their own (an admin then picks the real
/// stream before it is shown to anyone).
bool isNewCustomDegree({
  required String? stream,
  required String text,
  required List<String> base,
  required List<String> approved,
}) {
  final name = text.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (stream == null) return false;
  if (stream != 'Others' && !kCustomDegreeStreams.contains(stream)) {
    return false;
  }
  if (name.length < 2 || name.length > 50) return false;
  if (!_degreeNamePattern.hasMatch(name)) return false;
  if (name.toLowerCase() == 'others' || name.toLowerCase() == 'other') {
    return false;
  }
  final key = name.toLowerCase();
  if (base.any((d) => d.toLowerCase() == key)) return false;
  return !approved.any((d) => d.toLowerCase() == key);
}

/// Maps a user-facing degree (per stream) to the curated `degree` key the
/// backend `GET /universities/curated` expects (a `Program.name`). Ported
/// from web/components/MentorForm.tsx CURATED_DEGREE_MAP_BY_STREAM — keep in
/// sync. A stream+degree absent here has no per-college curated dataset:
/// Discover can't narrow the college list by that degree and falls back to
/// the flat specialization list (Medical) or hides the Specialization filter.
const kCuratedDegreeMapByStream = <String, Map<String, String>>{
  'Medical': {
    'DNB': 'DNB',
    'PG': 'MD/MS',
    'MD/MS': 'MD/MS',
    'Doctorate': 'MD/MS',
    'Others': 'MD/MS',
    'DM/MCh': 'DM/MCh',
    'Diploma': 'Diploma',
  },
  'Dental': {'MDS': 'MDS'},
  'Engineering': {
    'B.Tech/B.E': 'B.Tech',
    'M.Tech/M.E': 'M.Tech',
    'Diploma': 'Diploma-Engg',
  },
  'Law': {'UG': 'Law-UG', 'PG': 'Law-PG'},
};

/// The backend curated key for a stream+degree, or null when that
/// combination has no curated per-college dataset. See
/// [kCuratedDegreeMapByStream].
String? curatedDegreeKey(String? stream, String? degree) =>
    kCuratedDegreeMapByStream[stream]?[degree];

/// The deduped curated-degree keys for a stream, precomputed ONCE per
/// stream rather than rebuilt with `.toList()` on every widget build.
/// This matters because callers pass this list straight into
/// `streamWideSpecializationsProvider`'s family key
/// (`({String stream, List<String> curatedDegrees})`) — a Dart record's
/// `==` delegates to each field's own `==`, and `List<String>`'s `==` is
/// plain identity equality (two lists with identical contents are still
/// `!=` if they're different instances). A fresh `.toList()` every build
/// therefore looks like a brand-new family argument every time, so
/// Riverpod never reuses the in-flight/completed provider: each rebuild
/// starts a new fetch that gets abandoned by the next rebuild before it
/// can ever be observed resolved — the watched value is stuck at "loading"
/// forever. Returning the SAME list instance for a given stream fixes the
/// family cache key so the fetch actually completes and renders.
final Map<String, List<String>> kCuratedDegreesForStream = {
  for (final entry in kCuratedDegreeMapByStream.entries)
    entry.key: List.unmodifiable(entry.value.values.toSet()),
};

/// Streams with their own real per-college dataset — ported from web's
/// `STREAMS_WITH_COLLEGE_DATA` (MentorForm.tsx). For these streams, a
/// Doctorate/Others degree still gets a Specialization field even though
/// [kCuratedDegreeMapByStream] has no entry for it: the field is populated
/// by unioning specializations across every curated degree the stream *does*
/// have (its "stream-wide" list), the same mechanism Medical's Doctorate/
/// Others already uses. Without this, e.g. Dental + Doctorate has a curated
/// key of null and previously showed no Specialization field at all.
const kStreamsWithCollegeData = {'Dental', 'Engineering', 'Law'};

/// Whether stream+degree should show a stream-wide-union Specialization
/// field despite having no curated key of its own. See
/// [kStreamsWithCollegeData].
bool needsStreamWideSpecialization(String? stream, String? degree) =>
    kStreamsWithCollegeData.contains(stream) &&
    (degree == 'Doctorate' || degree == 'Others');

/// Shown for Medical-stream mentors on any degree except UG (which has no
/// specialization yet) — ported 1:1 from web/lib/options.ts
/// MEDICAL_SPECIALIZATIONS, kept in sync manually.
const kMedicalSpecializations = [
  'General Medicine',
  'Anaesthesiology',
  'General Surgery',
  'Orthopaedics',
  'Paediatrics',
  'Obstetrics and Gynaecology',
  'Cardiology',
  'Radio Diagnosis',
  'Critical Care Medicine',
  'Ophthalmology',
  'Emergency Medicine',
  'Neurology',
  'Urology',
  'Medical Gastroenterology',
  'Nephrology',
  'Medical Oncology',
  'Respiratory Medicine',
  'Pathology',
  'Surgical Oncology',
  'Radiation Oncology',
  'Otorhinolaryngology (ENT)',
  'Family Medicine',
  'Neuro Surgery',
  'Surgical Gastroenterology',
  'Cardio Vascular & Thoracic Surgery (Direct 6 Years Course)',
  'Neuro Surgery (Direct 6 Years Course)',
  'Reproductive Medicine',
  'Minimal Access Surgery',
  'Arthroplasty',
  'Dermatology, Venereology and Leprosy',
  'Psychiatry',
  'Cardiac Anaesthesia',
  'Spine Surgery',
  'Interventional Cardiology',
  'Clinical Haematology',
  'Endocrinology',
  'Microbiology',
  'Nuclear Medicine',
  'Vascular Surgery',
  'Neonatology',
  'Paediatric Cardiology',
  'Interventional Radiology',
  'Plastic & Reconstructive Surgery',
  'Head & Neck Oncology',
  'Paediatric Hemato-Oncology',
  'Clinical Immunology and Rheumatology',
  'Onco-Anaesthesia',
  'Paediatric Critical Care',
  'Gynaecological Oncology',
  'Biochemistry',
  'Immunohematology and Blood Transfusion',
  'Maternal & Foetal Medicine',
  'Plastic & Reconstructive Surgery (Direct 6 Years Course)',
  'Cardio Vascular & Thoracic Surgery',
  'Neuro Anaesthesia',
  'Cardiac Electrophysiology',
  'Paediatric Surgery (Direct 6 Years Course)',
  'Transplant Anaesthesia',
  'Palliative Medicine',
  'Vitreo Retinal Surgery',
  'Community Medicine',
  'Neurovascular Intervention',
  'Paediatric Anaesthesia',
  'Hand & Micro Surgery',
  'Paediatric Gastroenterology',
  'Pain Medicine',
  'Renal Transplant',
  'Thoracic Surgery',
  'Trauma & Acute Care Surgery',
  'Hospital Administration',
  'Paediatric Nephrology',
  'Paediatric Neurology',
  'Physiology',
  'Sports Medicine',
  'Anatomy',
  'Infectious Diseases',
  'Minimally Invasive Gynaecologic Surgery',
  'Pharmacology',
  'Colorectal Surgery',
  'Forensic Medicine',
  'Minimal Access Urology',
  'Paediatric Surgery',
  'Paediatric Urology',
  'Trauma Anaesthesia & Critical Care',
  'Addiction Psychiatry',
  'Liver Transplantation',
  'Physical Medicine and Rehabilitation',
  'Stroke Medicine',
  'Bariatric Surgery',
  'Breast Imaging',
  'Fetal Radiology',
  'Geriatric Medicine',
  'Medical Genetics',
  'Musculoskeletal Radiology (MSK Radiology)',
  'Paediatric Endocrinology',
  'Child and Adolescent Psychiatry',
  'Paediatric Emergency Medicine',
  'Paediatric Orthopaedics',
];

const kCurrentStatuses = ['Currently Studying', 'Graduated'];

// "Intern" covers the compulsory rotatory internship year that follows
// final-year MBBS/BDS before graduation — not a numbered academic year, but
// still part of "Currently Studying".
const kYearsOfStudy = [
  '1st Year',
  '2nd Year',
  '3rd Year',
  '4th Year',
  '5th Year',
  '6th Year',
  'Intern',
];

// Fixed picklist a reviewer selects highlight tags from when writing a
// university review — mirrors backend/src/modules/university-reviews/dto/
// review-tags.ts (REVIEW_TAGS) exactly. Validated server-side, so keep the
// two in sync rather than adding options only on one side.
const kReviewTags = [
  'Great faculty',
  'Toxic seniors',
  'Good hostel',
  'Poor hostel',
  'Stipend on time',
  'Stipend delayed',
  'Great exposure',
  'Heavy workload',
  'Good placement',
  'Highly recommended',
  'Not recommended',
  'Worth the fees',
];
