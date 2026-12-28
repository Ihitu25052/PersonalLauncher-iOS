// Replacement for zsign's common/log.cpp: keeps messages in memory instead of writing to stdout.
#include "log.h"
#include "PLZLog.h"

int ZLog::g_nLogLevel = ZLog::E_INFO;
static string g_log;

void PLLogReset() { g_log.clear(); }
const string &PLLogText() { return g_log; }

void ZLog::_Print(const char *szLog, int) { g_log += szLog; }
void ZLog::Print(int nLevel, const char *szLog) { if (g_nLogLevel >= nLevel) _Print(szLog); }
void ZLog::PrintV(int nLevel, const char *szFormat, ...) { if (g_nLogLevel >= nLevel) { FORMAT_V(szFormat, szLog); _Print(szLog); } }
bool ZLog::Error(const char *szLog) { _Print(szLog); return false; }
bool ZLog::ErrorV(const char *szFormat, ...) { FORMAT_V(szFormat, szLog); _Print(szLog); return false; }
bool ZLog::Success(const char *szLog) { _Print(szLog); return true; }
bool ZLog::SuccessV(const char *szFormat, ...) { FORMAT_V(szFormat, szLog); _Print(szLog); return true; }
bool ZLog::PrintResult(bool bSuccess, const char *szLog) { return bSuccess ? Success(szLog) : Error(szLog); }
bool ZLog::PrintResultV(bool bSuccess, const char *szFormat, ...) { FORMAT_V(szFormat, szLog); return bSuccess ? Success(szLog) : Error(szLog); }
bool ZLog::Warn(const char *szLog) { _Print(szLog); return false; }
bool ZLog::WarnV(const char *szFormat, ...) { FORMAT_V(szFormat, szLog); _Print(szLog); return false; }
void ZLog::Print(const char *szLog) { Print(E_INFO, szLog); }
void ZLog::PrintV(const char *szFormat, ...) { FORMAT_V(szFormat, szLog); Print(E_INFO, szLog); }
void ZLog::Debug(const char *szLog) { Print(E_DEBUG, szLog); }
void ZLog::DebugV(const char *szFormat, ...) { FORMAT_V(szFormat, szLog); Print(E_DEBUG, szLog); }
