const mongoose = require('mongoose');

// One document (key: 'app') holds the app version info and general settings.
const schema = new mongoose.Schema({
  key: { type: String, required: true, unique: true },
  latestVersion: { type: String, default: '' },
  minSupportedVersion: { type: String, default: '' },
  downloadUrl: { type: String, default: '' },
  releaseNotes: { type: String, default: '' },
  supportEmail: { type: String, default: '' },
  maintenanceMode: { type: Boolean, default: false },
  maintenanceMessage: { type: String, default: '' },
  updatedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'AdminUser', default: null },
}, { timestamps: true });

module.exports = mongoose.model('AppSetting', schema);