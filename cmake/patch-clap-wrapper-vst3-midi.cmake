# Apply the maintained, deterministic MIDI-bus fixes to the pinned clap-wrapper source.
# Called by CMake after FetchContent_MakeAvailable(scemu_clap_wrapper).
if(NOT DEFINED WRAPPER_SOURCE_DIR OR NOT IS_DIRECTORY "\${WRAPPER_SOURCE_DIR}")
  message(FATAL_ERROR "WRAPPER_SOURCE_DIR must point at the populated clap-wrapper source tree")
endif()

function(replace_once relative_path old_text new_text)
  set(full_path "\${WRAPPER_SOURCE_DIR}/\${relative_path}")
  if(NOT EXISTS "\${full_path}")
    message(FATAL_ERROR "Pinned clap-wrapper file is missing: \${relative_path}")
  endif()

  file(READ "\${full_path}" content)
  string(REPLACE "\r\n" "\n" content "\${content}")
  string(FIND "\${content}" "\${old_text}" old_position)
  if(NOT old_position EQUAL -1)
    string(REPLACE "\${old_text}" "\${new_text}" updated "\${content}")
    file(WRITE "\${full_path}" "\${updated}")
    return()
  endif()

  string(FIND "\${content}" "\${new_text}" new_position)
  if(NOT new_position EQUAL -1)
    return()
  endif()

  message(FATAL_ERROR
    "The pinned clap-wrapper source no longer matches the maintained VST3 MIDI fix: \${relative_path}. "
    "Review cmake/patch-clap-wrapper-vst3-midi.cmake before updating the pinned wrapper.")
endfunction()

replace_once("src/detail/vst3/process.cpp" [=[
          Vst::ParamValue value;
          int32 offset;
          if (k->getPoint(nums - 1, offset, value) == kResultOk)
          {
            // create MIDI event
            clap_multi_event_t n;
            n.param.header.type = CLAP_EVENT_MIDI;
            n.param.header.flags = 0;
            n.param.header.space_id = CLAP_CORE_EVENT_SPACE_ID;
            n.param.header.time = offset;
            n.param.header.size = sizeof(clap_event_midi_t);
            n.midi.port_index = 0;

            switch (param->controller)
            {
              case Vst::ControllerNumbers::kAfterTouch:
                n.midi.data[0] = 0xD0 | param->channel;
                n.midi.data[1] = param->asClapValue(value);
                n.midi.data[2] = 0;
                break;
              case Vst::ControllerNumbers::kPitchBend:
              {
                auto val = (uint16_t)param->asClapValue(value);
                n.midi.data[0] = 0xE0 | param->channel;  // $Ec
                n.midi.data[1] = (val & 0x7F);           // LSB
                n.midi.data[2] = (val >> 7) & 0x7F;      // MSB
              }
              break;
              case Vst::ControllerNumbers::kCtrlProgramChange:
              {
                auto val = (uint16_t)param->asClapValue(value);
                n.midi.data[0] = 0xC0 | param->channel;  // $Cc
                n.midi.data[1] = (val & 0x7F);           // only one byte
                n.midi.data[2] = 0;
              }
              break;
              default:
                n.midi.data[0] = 0xB0 | param->channel;
                n.midi.data[1] = param->controller;
                n.midi.data[2] = param->asClapValue(value);
                break;
            }

            _eventindices.push_back(_events.size());
            _events.push_back(n);
          }
]=] [=[
          for (decltype(nums) point = 0; point < nums; ++point)
          {
            Vst::ParamValue value;
            int32 offset;
            if (k->getPoint(point, offset, value) == kResultOk)
            {
              clap_multi_event_t n;
              n.param.header.type = CLAP_EVENT_MIDI;
              n.param.header.flags = 0;
              n.param.header.space_id = CLAP_CORE_EVENT_SPACE_ID;
              n.param.header.time = offset;
              n.param.header.size = sizeof(clap_event_midi_t);
              n.midi.port_index = param->bus;

              switch (param->controller)
              {
                case Vst::ControllerNumbers::kAfterTouch:
                  n.midi.data[0] = 0xD0 | param->channel;
                  n.midi.data[1] = param->asClapValue(value);
                  n.midi.data[2] = 0;
                  break;
                case Vst::ControllerNumbers::kPitchBend:
                {
                  auto val = (uint16_t)param->asClapValue(value);
                  n.midi.data[0] = 0xE0 | param->channel;  // $Ec
                  n.midi.data[1] = (val & 0x7F);           // LSB
                  n.midi.data[2] = (val >> 7) & 0x7F;      // MSB
                }
                break;
                case Vst::ControllerNumbers::kCtrlProgramChange:
                {
                  auto val = (uint16_t)param->asClapValue(value);
                  n.midi.data[0] = 0xC0 | param->channel;  // $Cc
                  n.midi.data[1] = (val & 0x7F);           // only one byte
                  n.midi.data[2] = 0;
                }
                break;
                default:
                  n.midi.data[0] = 0xB0 | param->channel;
                  n.midi.data[1] = param->controller;
                  n.midi.data[2] = param->asClapValue(value);
                  break;
              }

              _eventindices.push_back(_events.size());
              _events.push_back(n);
            }
          }
]=])

replace_once("src/detail/vst3/process.cpp" "n.note.port_index = 0;"
  "n.note.port_index = static_cast<int16_t>(vstevent.busIndex);")
replace_once("src/detail/vst3/process.cpp" "n.noteexpression.port_index = 0;"
  "n.noteexpression.port_index = static_cast<int16_t>(vstevent.busIndex);")
replace_once("src/detail/vst3/process.cpp" "n.sysex.port_index = 0;"
  "n.sysex.port_index = static_cast<uint16_t>(vstevent.busIndex);")
replace_once("src/detail/vst3/process.cpp" "n.midi.port_index = 0;"
  "n.midi.port_index = static_cast<uint16_t>(vstevent.busIndex);")

replace_once("src/detail/vst3/process.cpp" "oe.busIndex = 0;  // FIXME - multi-out midi still needs work"
  "oe.busIndex = nevt->port_index;")
replace_once("src/detail/vst3/process.cpp" [=[
      Steinberg::Vst::Event oe{};
      oe.busIndex = 0;
      oe.sampleOffset = mevt->header.time;
]=] [=[
      Steinberg::Vst::Event oe{};
      oe.busIndex = mevt->port_index;
      oe.sampleOffset = mevt->header.time;
]=])
replace_once("src/detail/vst3/process.cpp" [=[
      Steinberg::Vst::Event oe{};
      oe.busIndex = 0;
      oe.sampleOffset = sevt->header.time;
]=] [=[
      Steinberg::Vst::Event oe{};
      oe.busIndex = sevt->port_index;
      oe.sampleOffset = sevt->header.time;
]=])

replace_once("src/detail/vst3/parameter.h" [=[
  bool isMidi = false;
  bool isPreset = false;
  uint8_t channel = 0;
]=] [=[
  bool isMidi = false;
  bool isPreset = false;
  uint8_t bus = 0;
  uint8_t channel = 0;
]=])
replace_once("src/detail/vst3/parameter.cpp" [=[
Vst3Parameter::Vst3Parameter(const Steinberg::Vst::ParameterInfo &vst3info, uint8_t /*bus*/,
                             uint8_t channel, uint8_t cc)
]=] [=[
Vst3Parameter::Vst3Parameter(const Steinberg::Vst::ParameterInfo &vst3info, uint8_t bus,
                             uint8_t channel, uint8_t cc)
]=])
replace_once("src/detail/vst3/parameter.cpp" [=[
  , max_value(127)
  , isMidi(true)
  , channel(channel)
]=] [=[
  , max_value(127)
  , isMidi(true)
  , bus(bus)
  , channel(channel)
]=])

replace_once("src/wrapasvst3.h" [=[
  bool _useIMidiMapping = false;
  Vst::ParamID _IMidiMappingIDs[16][Vst::ControllerNumbers::kCountCtrlNumber] =
      {};  // 16 MappingIDs for 16 Channels
]=] [=[
  bool _useIMidiMapping = false;
  static constexpr uint32_t MAX_MIDI_INPUT_PORTS = 16;
  uint8_t _numMidiInputPorts = 0;
  Vst::ParamID _IMidiMappingIDs[MAX_MIDI_INPUT_PORTS][16][Vst::ControllerNumbers::kCountCtrlNumber] =
      {};  // per-port, per-channel controller mapping
]=])

replace_once("src/wrapasvst3.cpp" [=[
  // for my first Event bus and for MIDI channel 0 and for MIDI CC Volume only
  if (busIndex == 0)  // && channel == 0) // && midiControllerNumber == Vst::kCtrlVolume)
  {
    if (midiControllerNumber < Vst::kCountCtrlNumber)  // with program change
    {
      id = _IMidiMappingIDs[channel][midiControllerNumber];
]=] [=[
  // Each MIDI input bus maps to its corresponding CLAP note port.
  if (busIndex >= 0 && busIndex < _numMidiInputPorts && channel >= 0 && channel < 16)
  {
    if (midiControllerNumber < Vst::kCountCtrlNumber)  // with program change
    {
      id = _IMidiMappingIDs[busIndex][channel][midiControllerNumber];
]=])
replace_once("src/wrapasvst3.cpp" [=[
    if (busIndex == 0)
    {
      if ((channel >= 0) && (channel < (Steinberg::int32)_MIDIUnits.size()))
      {
        unitId = _MIDIUnits[channel];
]=] [=[
    if (busIndex >= 0 && busIndex < _numMidiInputPorts &&
        channel >= 0 && channel < _numMidiChannels)
    {
      const auto unitIndex = static_cast<size_t>(busIndex) * _numMidiChannels + channel;
      if (unitIndex < _MIDIUnits.size())
      {
        unitId = _MIDIUnits[unitIndex];
]=])
replace_once("src/wrapasvst3.cpp" [=[
  _useIMidiMapping = checkMIDIDialectSupport();

  _vst3specifics = (clap_plugin_as_vst3_t *)plugin->get_extension(plugin, CLAP_PLUGIN_AS_VST3);
]=] [=[
  _useIMidiMapping = checkMIDIDialectSupport();
  _numMidiInputPorts = 0;
  if (auto noteports = _plugin->_ext._noteports; noteports)
  {
    const auto inputPortCount = noteports->count(plugin, true);
    _numMidiInputPorts = static_cast<uint8_t>(
        inputPortCount < MAX_MIDI_INPUT_PORTS ? inputPortCount : MAX_MIDI_INPUT_PORTS);
  }

  _vst3specifics = (clap_plugin_as_vst3_t *)plugin->get_extension(plugin, CLAP_PLUGIN_AS_VST3);
]=])
replace_once("src/wrapasvst3.cpp" [=[
    for (uint8_t channel = 0; channel < _numMidiChannels; channel++)
    {
]=] [=[
    for (uint8_t bus = 0; bus < _numMidiInputPorts; ++bus)
    {
      for (uint8_t channel = 0; channel < _numMidiChannels; channel++)
      {
]=])
replace_once("src/wrapasvst3.cpp" "auto name = fmt::format(\"MIDI Channel {}\", channel + 1);"
  "auto name = fmt::format(\"MIDI Input {} / Channel {}\", bus + 1, channel + 1);")
replace_once("src/wrapasvst3.cpp" "Vst3Parameter::create(0, channel, i, x)"
  "Vst3Parameter::create(bus, channel, i, x)")
replace_once("src/wrapasvst3.cpp" "_IMidiMappingIDs[channel][i] = x++;"
  "_IMidiMappingIDs[bus][channel][i] = x++;")
replace_once("src/wrapasvst3.cpp" "Vst3Parameter::create(0, channel, Vst::ControllerNumbers::kCtrlProgramChange, x)"
  "Vst3Parameter::create(bus, channel, Vst::ControllerNumbers::kCtrlProgramChange, x)")
replace_once("src/wrapasvst3.cpp" [=[
        x++;
      }
    }
  }

  // setting up noteexpression
]=] [=[
        x++;
      }
      }
    }
  }

  // setting up noteexpression
]=])

message(STATUS "Applied/verified pinned clap-wrapper per-port VST3 MIDI routing")
