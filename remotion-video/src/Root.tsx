import { Composition } from "remotion";
import { RemotionDemo } from "./Composition";

export const RemotionRoot: React.FC = () => {
  return (
    <Composition
      id="RemotionDemo"
      component={RemotionDemo}
      durationInFrames={30}
      fps={30}
      width={1280}
      height={720}
      defaultProps={{ title: "nix-remotion" }}
    />
  );
};
