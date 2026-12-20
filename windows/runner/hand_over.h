#ifndef RUNNER_HAND_OVER_H_
#define RUNNER_HAND_OVER_H_

#include <string>
#include <vector>

// Passes this launch on to a copy of Hiemal that is already running (see
// lib/util/single_instance.dart). Returns true when it answered, and this
// process should end. Runs before the engine exists: a second copy must not
// touch the graphics driver just to leave again.
bool HandOverToRunningCopy(const std::vector<std::string>& arguments);

#endif  // RUNNER_HAND_OVER_H_