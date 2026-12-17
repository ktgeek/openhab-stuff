# frozen_string_literal: true

require "harmony"
require "zigbee"

rule "when family room lights turn on/off, turn on/off LEDs" do
  changed FamilyRoom_Lights_Switch

  run { |event| FamilyRoom_LED_Color.ensure.command(event.state) }
end

Harmony.rules("Family Room", FamilyRoom_Harmony_Activity, {
  FamilyRoom_Harmony_WatchTV_Switch => "Watch TV",
  FamilyRoom_Harmony_WatchPC_Switch => "Use PC",
  FamilyRoom_Harmony_ListenToMusic_Switch => "Listen to Music"
}.freeze)

channel(Zigbee::SINGLE_TAP, thing: FamilyRoom_Fan_Button_Battery.thing) { FamilyRoom_Lights_Switch.toggle }

channel(Zigbee::DOUBLE_TAP, thing: FamilyRoom_Fan_Button_Battery.thing) { FamilyRoom_CeilingFan_Light_Power.toggle }

channel(Zigbee::HOLD, thing: FamilyRoom_Fan_Button_Battery.thing) { FamilyRoom_CeilingFan_Power.toggle }

FAMILYROOM_HARMONY_HUB_MQTT = "mqtt:topic:26bcbec1ee:familyroom_harmony_hub_mqtt"
channel("FamilyRoomLEDS", thing: FAMILYROOM_HARMONY_HUB_MQTT, triggered: 1) { FamilyRoom_LED_Color.toggle }
channel("FamilyRoomLights", thing: FAMILYROOM_HARMONY_HUB_MQTT, triggered: 1) { FamilyRoom_Lights_Switch.toggle }
