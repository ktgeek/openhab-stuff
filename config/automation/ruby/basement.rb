# frozen_string_literal: true

require "harmony"
require "homeseer"
require "zwave"
require "tv_notification"

# OCCUPANCY_COUNT_LED_GROUPS = Array.new(7) { |i| items["Basement_Occupancy_Count_#{i.succ}"] }.freeze

received_command Basement_Movie_Switch, command: ON do
  Basement_Stairs_Switch.ensure.off
  Basement_Room_Lights_Switch.ensure.off
  Basement_TheaterLights.ensure.command(9)
  Basement_BarLights.ensure.command(2)

  after(10.seconds) { Basement_Movie_Switch.update(OFF) }
end

# when normal mode is turned on
received_command Basement_Normal_Switch, command: ON do
  Basement_Stairs_Switch.ensure.on
  Basement_TheaterLights.ensure.command(100)
  Basement_BarLights.ensure.command(100)

  after(10.seconds) { Basement_Normal_Switch.update(OFF) }
end

BASEMENT_HARMONY_HUB_MQTT = "mqtt:topic:26bcbec1ee:basement_harmony_hub_mqtt"
channel("BasementMovie", thing: BASEMENT_HARMONY_HUB_MQTT, triggered: 1) { Basement_Movie_Switch.on }
channel("BasementNormal", thing: BASEMENT_HARMONY_HUB_MQTT, triggered: 1) { Basement_Normal_Switch.on }
channel("BasementWallOutlet", thing: BASEMENT_HARMONY_HUB_MQTT, triggered: 1) { Basement_WallOutlet_Switch.toggle }

Harmony.rules("Basement", Basement_Harmony_Activity, {
  Basement_Harmony_WatchAppleTV_Switch => "Watch AppleTV"
  # Basement_Harmony_PlayPS5_Switch => "Play PS5",
  # Basement_Harmony_UseComputer_Switch => "Use Computer",
  # Basement_Harmony_PlaySwitch_Switch => "Play Switch",
  # Basement_Harmony_ListenToAppleTV_Switch => "Listen to AppleTV"
}.freeze)

rule "When the count of the occupancy sensor changes" do
  updated Basement_Occupancy_Counters.members

  run do |event|
    after(25.milliseconds) { Basement_Total_Occupancy.update(Basement_Occupancy_Counters.members.sum(&:state)) }

    sensor = items["#{event.item.name.partition('_').first}_Occupancy_Sensor"]
    sensor.update(event.state.positive? ? ON : OFF)
  end
end

# When the count of the occupancy sensor changes
updated Basement_Deadend_Occupancy_Counters.members do
  after(25.milliseconds) do
    Basement_Deadend_Occupancy.update(Basement_Deadend_Occupancy_Counters.members.sum(&:state))
  end
end

rule "when someone enters/leaves downstairs" do
  changed Basement_Total_Occupancy

  run do
    if Basement_Total_Occupancy.state.positive? &&
       Basement_Total_Occupancy.previous_state(skip_equal: true) < Basement_Total_Occupancy.state
      Basement_Stairs_Switch.ensure.on
      TvNotification.notify(
        message: "Someone has entered the basement",
        only: Basement_TV_Toast,
        avoid_appletv: false
      )
    end

    ensure_states do
      Basement_Occupancy_LEDs.members.command([Basement_Total_Occupancy.state, Homeseer::LedColor::WHITE].min)

      # Turn on and off LEDs to do a "meter" of how many people are in the basement
      # commenting out for now. It was fun to figure out but not super useful and just causes a zwave event storm.
      # OCCUPANCY_COUNT_LED_GROUPS[0, Basement_Total_Occupancy.state].each do |led_group|
      #   led_group.members.command(Homeseer::LedColor::BLUE)
      # end
      # OCCUPANCY_COUNT_LED_GROUPS[Basement_Total_Occupancy.state..]&.each do |led_group|
      #   led_group.members.command(Homeseer::LedColor::OFF)
      # end
    end
  end
end

changed(Basement_Total_Occupancy, to: ..0, for: 120.seconds) { Basement_All_Lights.members.ensure.off }

rule "when someone enters/leaves the exercise room" do
  changed ExerciseRoom_Hiome_Occupancy_Count

  run do
    ensure_states do
      if ExerciseRoom_Hiome_Occupancy_Count.state.positive?
        ExerciseRoom_Light.on
        ExerciseRoom_BikeTrainer_Switch.on if ExerciseRoom_BikeTrainer_Enabled.on?
      end
    end
  end
end

rule "when someone leaves the deadend" do
  changed Basement_Deadend_Occupancy, to: ..0, for: 90.seconds

  run do
    ensure_states do
      ExerciseRoom_Light.off
      ExerciseRoom_BikeTrainer_Switch.off
    end
  end
end

rule "when the exercise room door is closed" do
  changed ExerciseRoom_Hiome_Door_Contact, to: CLOSED

  run do
    ensure_states do
      if Basement_Deadend_Occupancy.state < 1
        Basement_Hallway_Lights_Switch.off
        ExerciseRoom_Light.off
        ExerciseRoom_BikeTrainer_Switch.off
      end

      Basement_Stairs_Switch.off if Basement_Hiome_Occupancy_Count.state < 1
    end
  end
end

rule "when the exercise room door is open" do
  changed ExerciseRoom_Hiome_Door_Contact, to: OPEN

  run { Basement_Stairs_Switch.ensure.on }

  only_if { Basement_Hiome_Occupancy_Count.state < 1 }
end

updated(ExerciseRoom_DimmerLights_Scene_1, to: ZWave::Paddle::TWO_CLICKS) { Basement_Stairs_Switch.ensure.on }

updated(ExerciseRoom_DimmerLights_Scene_1, to: ZWave::Paddle::THREE_CLICKS) do
  ExerciseRoom_BikeTrainer_Enabled.on
  ExerciseRoom_BikeTrainer_Switch.ensure.on
end

updated(ExerciseRoom_DimmerLights_Scene_2, to: ZWave::Paddle::TWO_CLICKS) { Basement_Stairs_Switch.ensure.off }

updated(ExerciseRoom_DimmerLights_Scene_2, to: ZWave::Paddle::THREE_CLICKS) do
  ExerciseRoom_BikeTrainer_Enabled.off
  ExerciseRoom_BikeTrainer_Switch.ensure.off
end

changed(BasementHallway_Hiome_Occupancy_Count, to: 1..) { Basement_Hallway_Lights_Switch.ensure.on }

changed(BasementHallway_Hiome_Occupancy_Count, to: ..0, for: 60.seconds) { Basement_Hallway_Lights_Switch.ensure.off }
