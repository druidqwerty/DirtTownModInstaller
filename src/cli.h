#pragma once

#include <string>
#include <vector>

namespace dtinst {

bool HasCliFlag(const std::vector<std::string>& args);
int RunCli(const std::vector<std::string>& args);

} // namespace dtinst
