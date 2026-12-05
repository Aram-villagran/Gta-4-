#include "liberty/game/road_network.hpp"

#include <algorithm>
#include <cmath>
#include <utility>

#include <glm/geometric.hpp>
#include <glm/vec2.hpp>

namespace liberty::game {

namespace {

glm::vec2 direction_of(const glm::vec2& from, const glm::vec2& to) {
  const glm::vec2 delta = to - from;
  const float distance = glm::length(delta);
  if (distance < 1.0e-5f) {
    return glm::vec2(0.0f, 1.0f);
  }
  return delta / distance;
}

/// Normal izquierda de una direccion unitaria en el plano XZ.
glm::vec2 left_of(const glm::vec2& direction) {
  return glm::vec2(-direction.y, direction.x);
}

}  // namespace

RoadNodeId RoadNetwork::add_node(const glm::vec2& position) {
  nodes_.push_back(RoadNode{position});
  return static_cast<RoadNodeId>(nodes_.size() - 1);
}

LaneId RoadNetwork::add_lane(RoadNodeId from, RoadNodeId to, float offset,
                             float speed_limit) {
  const glm::vec2 start = node(from).position;
  const glm::vec2 end = node(to).position;
  const glm::vec2 direction = direction_of(start, end);
  const glm::vec2 left = left_of(direction);

  Lane lane;
  lane.from = from;
  lane.to = to;
  lane.start = start + left * offset;
  lane.end = end + left * offset;
  lane.length = glm::length(lane.end - lane.start);
  lane.speed_limit = speed_limit;
  lane.lateral_offset = offset;
  lanes_.push_back(std::move(lane));
  return static_cast<LaneId>(lanes_.size() - 1);
}

bool RoadNetwork::connect(LaneId from, LaneId to) {
  if (from >= lanes_.size() || to >= lanes_.size()) {
    return false;
  }
  if (lanes_[from].to != lanes_[to].from) {
    return false;
  }
  lanes_[from].next.push_back(to);
  return true;
}

std::size_t RoadNetwork::node_count() const { return nodes_.size(); }

std::size_t RoadNetwork::lane_count() const { return lanes_.size(); }

const RoadNode& RoadNetwork::node(RoadNodeId id) const { return nodes_.at(id); }

const Lane& RoadNetwork::lane(LaneId id) const { return lanes_.at(id); }

glm::vec2 RoadNetwork::point_at(LaneId id, float s) const {
  const Lane& target = lane(id);
  const float clamped = std::clamp(s, 0.0f, target.length);
  const float fraction = target.length > 1.0e-5f ? clamped / target.length : 0.0f;
  return target.start + (target.end - target.start) * fraction;
}

glm::vec2 RoadNetwork::point_at_offset(LaneId id, float s,
                                       float lateral) const {
  const Lane& target = lane(id);
  const glm::vec2 direction = direction_of(target.start, target.end);
  return point_at(id, s) + left_of(direction) * lateral;
}

float RoadNetwork::heading_at(LaneId id) const {
  const Lane& target = lane(id);
  const glm::vec2 direction = direction_of(target.start, target.end);
  return std::atan2(direction.x, direction.y);
}

const std::vector<LaneId>& RoadNetwork::next_lanes(LaneId id) const {
  return lane(id).next;
}

RoadNetwork RoadNetwork::make_cross(float arm_length, float lane_offset,
                                    float speed_limit) {
  RoadNetwork network;
  const RoadNodeId center = network.add_node(glm::vec2(0.0f, 0.0f));
  const RoadNodeId north = network.add_node(glm::vec2(0.0f, arm_length));
  const RoadNodeId south = network.add_node(glm::vec2(0.0f, -arm_length));
  const RoadNodeId east = network.add_node(glm::vec2(arm_length, 0.0f));
  const RoadNodeId west = network.add_node(glm::vec2(-arm_length, 0.0f));

  // Conduccion por la derecha: cada sentido usa desplazamiento negativo
  // respecto a su propio eje de marcha.
  const LaneId north_in = network.add_lane(north, center, -lane_offset,
                                           speed_limit);  // hacia -Z
  const LaneId north_out =
      network.add_lane(center, north, -lane_offset, speed_limit);
  const LaneId south_in = network.add_lane(south, center, -lane_offset,
                                           speed_limit);  // hacia +Z
  const LaneId south_out =
      network.add_lane(center, south, -lane_offset, speed_limit);
  const LaneId east_in = network.add_lane(east, center, -lane_offset,
                                          speed_limit);  // hacia -X
  const LaneId east_out =
      network.add_lane(center, east, -lane_offset, speed_limit);
  const LaneId west_in = network.add_lane(west, center, -lane_offset,
                                          speed_limit);  // hacia +X
  const LaneId west_out =
      network.add_lane(center, west, -lane_offset, speed_limit);

  network.connect(north_in, south_out);
  network.connect(south_in, north_out);
  network.connect(east_in, west_out);
  network.connect(west_in, east_out);
  return network;
}

RoadNetwork RoadNetwork::make_ring(float side_length, float lane_offset,
                                   float speed_limit) {
  RoadNetwork network;
  const RoadNodeId southwest = network.add_node(glm::vec2(0.0f, 0.0f));
  const RoadNodeId southeast = network.add_node(glm::vec2(side_length, 0.0f));
  const RoadNodeId northeast =
      network.add_node(glm::vec2(side_length, side_length));
  const RoadNodeId northwest = network.add_node(glm::vec2(0.0f, side_length));

  const LaneId south_side =
      network.add_lane(southwest, southeast, -lane_offset, speed_limit);
  const LaneId east_side =
      network.add_lane(southeast, northeast, -lane_offset, speed_limit);
  const LaneId north_side =
      network.add_lane(northeast, northwest, -lane_offset, speed_limit);
  const LaneId west_side =
      network.add_lane(northwest, southwest, -lane_offset, speed_limit);

  network.connect(south_side, east_side);
  network.connect(east_side, north_side);
  network.connect(north_side, west_side);
  network.connect(west_side, south_side);
  return network;
}

}  // namespace liberty::game
