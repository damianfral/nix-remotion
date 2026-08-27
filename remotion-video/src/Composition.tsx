import { AbsoluteFill, useCurrentFrame, interpolate } from "remotion";

export const RemotionDemo: React.FC<{ title: string }> = ({ title }) => {
  const frame = useCurrentFrame();
  const opacity = interpolate(frame, [0, 10], [0, 1], {
    extrapolateRight: "clamp",
  });

  return (
    <AbsoluteFill
      style={{
        backgroundColor: "white",
        justifyContent: "center",
        alignItems: "center",
        opacity,
        fontSize: 96,
        fontWeight: "bold",
        color: "#111",
      }}
    >
      {title}
    </AbsoluteFill>
  );
};
